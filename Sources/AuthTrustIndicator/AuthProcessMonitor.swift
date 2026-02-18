import AppKit
import ApplicationServices
import AuthTrustCore

final class AuthProcessMonitor {
    typealias StateChangeHandler = (AuthState) -> Void

    var onStateChange: StateChangeHandler?

    private let stateTriggerBundleIdentifiers = [
        "com.apple.SecurityAgent"
    ]

    private let workspace = NSWorkspace.shared
    private let detector = AuthProcessDetector()
    private var launchObserver: NSObjectProtocol?
    private var terminateObserver: NSObjectProtocol?
    private var activateObserver: NSObjectProtocol?
    private var deactivateObserver: NSObjectProtocol?
    private var axObservers: [pid_t: AXObserver] = [:]
    private var accessibilityTrusted = false

    func start() {
        requestAccessibilityTrustIfNeeded()

        launchObserver = workspace.notificationCenter.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard
                let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            else {
                return
            }
            self?.handleLaunchOrActivation(app)
        }

        terminateObserver = workspace.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard
                let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            else {
                return
            }
            self?.handleTermination(app)
        }

        activateObserver = workspace.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard
                let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            else {
                return
            }
            self?.handleLaunchOrActivation(app)
        }

        deactivateObserver = workspace.notificationCenter.addObserver(
            forName: NSWorkspace.didDeactivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.reconcileAuthState()
        }

        reconcileAuthState()
    }

    func stop() {
        if let launchObserver {
            workspace.notificationCenter.removeObserver(launchObserver)
            self.launchObserver = nil
        }

        if let terminateObserver {
            workspace.notificationCenter.removeObserver(terminateObserver)
            self.terminateObserver = nil
        }

        if let activateObserver {
            workspace.notificationCenter.removeObserver(activateObserver)
            self.activateObserver = nil
        }

        if let deactivateObserver {
            workspace.notificationCenter.removeObserver(deactivateObserver)
            self.deactivateObserver = nil
        }

        removeAllAXObservers()
        detector.reset()
        emitState()
    }

    private func handleLaunchOrActivation(_ app: NSRunningApplication) {
        if let observed = observedApplication(from: app), detector.isStateTriggerProcess(observed) {
            attachAXObserverIfNeeded(for: observed.processIdentifier)
        }
        reconcileAuthState()
    }

    private func handleTermination(_ app: NSRunningApplication) {
        detachAXObserver(for: app.processIdentifier)
        reconcileAuthState()
    }

    fileprivate func reconcileAuthState() {
        let observedApps = discoverObservedApplications()
        detector.reset()

        for app in observedApps where detector.isStateTriggerProcess(app) {
            attachAXObserverIfNeeded(for: app.processIdentifier)

            if !accessibilityTrusted || hasVisibleWindow(for: app.processIdentifier) {
                _ = detector.handleLaunch(app)
            }
        }

        let livePIDs = Set(observedApps.map(\.processIdentifier))
        for trackedPID in Array(axObservers.keys) where !livePIDs.contains(trackedPID) {
            detachAXObserver(for: trackedPID)
        }

        emitState()
    }

    private func emitState() {
        onStateChange?(detector.currentState)
    }

    private func discoverObservedApplications() -> [ObservedApplication] {
        var appsByPID: [pid_t: NSRunningApplication] = [:]

        for app in workspace.runningApplications {
            appsByPID[app.processIdentifier] = app
        }

        for bundleIdentifier in stateTriggerBundleIdentifiers {
            for app in NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier) {
                appsByPID[app.processIdentifier] = app
            }
        }

        return appsByPID.values.compactMap(observedApplication(from:))
    }

    private func observedApplication(from app: NSRunningApplication) -> ObservedApplication? {
        guard app.processIdentifier > 0 else {
            return nil
        }

        let executablePath: String?
        if let executableURL = app.executableURL {
            executablePath = executableURL.path
        } else if let bundleURL = app.bundleURL,
                  let bundle = Bundle(url: bundleURL),
                  let bundleExecutableURL = bundle.executableURL {
            executablePath = bundleExecutableURL.path
        } else {
            executablePath = nil
        }

        return ObservedApplication(
            processIdentifier: app.processIdentifier,
            bundleIdentifier: app.bundleIdentifier,
            localizedName: app.localizedName,
            executablePath: executablePath
        )
    }

    private func requestAccessibilityTrustIfNeeded() {
        let options: CFDictionary = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        accessibilityTrusted = AXIsProcessTrustedWithOptions(options)
    }

    private func attachAXObserverIfNeeded(for pid: pid_t) {
        guard accessibilityTrusted else {
            return
        }

        guard axObservers[pid] == nil else {
            return
        }

        var observer: AXObserver?
        let result = AXObserverCreate(pid, axObserverCallback, &observer)
        guard result == .success, let observer else {
            return
        }

        let appElement = AXUIElementCreateApplication(pid)
        let refcon = UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())
        let notifications: [CFString] = [
            kAXWindowCreatedNotification as CFString,
            kAXUIElementDestroyedNotification as CFString,
            kAXFocusedWindowChangedNotification as CFString,
            kAXMainWindowChangedNotification as CFString
        ]

        for notification in notifications {
            _ = AXObserverAddNotification(observer, appElement, notification, refcon)
        }

        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        axObservers[pid] = observer
    }

    private func detachAXObserver(for pid: pid_t) {
        guard let observer = axObservers.removeValue(forKey: pid) else {
            return
        }

        CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
    }

    private func removeAllAXObservers() {
        for pid in Array(axObservers.keys) {
            detachAXObserver(for: pid)
        }
    }

    private func hasVisibleWindow(for pid: pid_t) -> Bool {
        guard accessibilityTrusted else {
            return true
        }

        let appElement = AXUIElementCreateApplication(pid)
        guard let windowsValue = copyAXValue(from: appElement, attribute: kAXWindowsAttribute as CFString),
              let windows = windowsValue as? [AXUIElement] else {
            return false
        }

        for window in windows where isWindowVisible(window) {
            return true
        }

        return false
    }

    private func isWindowVisible(_ window: AXUIElement) -> Bool {
        if let minimizedValue = copyAXValue(from: window, attribute: kAXMinimizedAttribute as CFString) as? Bool,
           minimizedValue {
            return false
        }

        return true
    }

    private func copyAXValue(from element: AXUIElement, attribute: CFString) -> CFTypeRef? {
        var value: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(element, attribute, &value)
        guard result == .success else {
            return nil
        }
        return value
    }
}

private let axObserverCallback: AXObserverCallback = { _, _, _, refcon in
    guard let refcon else {
        return
    }

    let monitor = Unmanaged<AuthProcessMonitor>.fromOpaque(refcon).takeUnretainedValue()
    monitor.reconcileAuthState()
}
