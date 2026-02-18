import AppKit
import ApplicationServices
import AuthTrustCore
import os

final class AuthProcessMonitor {
    typealias StateChangeHandler = (AuthState) -> Void
    typealias AuthWindowBoundsChangeHandler = (CGRect?) -> Void
    typealias AccessibilityTrustChangeHandler = (Bool) -> Void

    var onStateChange: StateChangeHandler?
    var onAuthWindowBoundsChange: AuthWindowBoundsChangeHandler?
    var onAccessibilityTrustChange: AccessibilityTrustChangeHandler?

    private enum DefaultsKey {
        static let didPromptForAccessibility = "didPromptForAccessibility"
    }

    private let workspace = NSWorkspace.shared
    private let detector = AuthProcessDetector()
    private var launchObserver: NSObjectProtocol?
    private var terminateObserver: NSObjectProtocol?
    private var activateObserver: NSObjectProtocol?
    private var deactivateObserver: NSObjectProtocol?
    private var axObservers: [pid_t: AXObserver] = [:]
    private var accessibilityTrusted = false
    private var activeReconcileTimer: Timer?
    private let activeReconcileInterval: TimeInterval = 0.2
    private var pendingReconcileTimer: Timer?
    private let pendingReconcileInterval: TimeInterval = 0.2
    private var isReconciling = false
    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "com.authtrustindicator.app",
        category: "AuthProcessMonitor"
    )
    private var lastEmittedState: AuthState?
    private var lastEmittedAuthWindowBounds: CGRect?
    private var lastEmittedAccessibilityTrusted: Bool?

    func start() {
        requestAccessibilityTrustIfNeeded()
        emitAccessibilityTrust()
        logDebug("Monitor start. accessibilityTrusted=\(accessibilityTrusted)")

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
        stopActiveReconcileTimer()
        stopPendingReconcileTimer()
        detector.reset()
        logDebug("Monitor stop.")
        emitState()
        emitAuthWindowBounds(nil)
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
        guard !isReconciling else {
            return
        }

        isReconciling = true
        defer { isReconciling = false }

        refreshAccessibilityTrust()
        let observedApps = discoverObservedApplications()
        detector.reset()
        logDebug("Reconcile start. observedApps=\(observedApps.count)")
        var activeAuthWindowBounds: CGRect?
        var hasInvisibleStateTriggerCandidate = false

        for app in observedApps where detector.isStateTriggerProcess(app) {
            attachAXObserverIfNeeded(for: app.processIdentifier)

            let visibility = windowVisibility(for: app.processIdentifier)
            logDebug(
                "Candidate pid=\(app.processIdentifier) name=\(app.localizedName ?? "-") visible=\(visibility.isVisible) hasBounds=\(visibility.bounds != nil)"
            )
            if visibility.isVisible {
                _ = detector.handleLaunch(app)
                if activeAuthWindowBounds == nil {
                    activeAuthWindowBounds = visibility.bounds
                }
            } else {
                hasInvisibleStateTriggerCandidate = true
            }
        }

        let livePIDs = Set(observedApps.map(\.processIdentifier))
        for trackedPID in Array(axObservers.keys) where !livePIDs.contains(trackedPID) {
            detachAXObserver(for: trackedPID)
        }

        emitState()
        emitAuthWindowBounds(activeAuthWindowBounds)
        syncPendingReconcileTimer(
            hasInvisibleStateTriggerCandidate: hasInvisibleStateTriggerCandidate,
            state: detector.currentState
        )
    }

    private func emitState() {
        let state = detector.currentState
        syncActiveReconcileTimer(for: state)
        guard state != lastEmittedState else {
            return
        }
        logDebug("State transition \(String(describing: lastEmittedState)) -> \(String(describing: state))")
        lastEmittedState = state
        onStateChange?(state)
    }

    private func emitAuthWindowBounds(_ bounds: CGRect?) {
        if lastEmittedAuthWindowBounds == bounds {
            return
        }

        lastEmittedAuthWindowBounds = bounds
        onAuthWindowBoundsChange?(bounds)
    }

    private func emitAccessibilityTrust() {
        if lastEmittedAccessibilityTrusted == accessibilityTrusted {
            return
        }

        lastEmittedAccessibilityTrusted = accessibilityTrusted
        onAccessibilityTrustChange?(accessibilityTrusted)
    }

    private func syncActiveReconcileTimer(for state: AuthState) {
        switch state {
        case .idle:
            stopActiveReconcileTimer()
        case .authInProgress:
            startActiveReconcileTimerIfNeeded()
        }
    }

    private func startActiveReconcileTimerIfNeeded() {
        guard activeReconcileTimer == nil else {
            return
        }

        let timer = Timer(timeInterval: activeReconcileInterval, repeats: true) { [weak self] _ in
            self?.refreshActiveVisibility()
        }
        RunLoop.main.add(timer, forMode: .common)
        activeReconcileTimer = timer
        logDebug("Started active reconcile timer at \(activeReconcileInterval)s interval.")
    }

    private func stopActiveReconcileTimer() {
        if activeReconcileTimer != nil {
            logDebug("Stopped active reconcile timer.")
        }
        activeReconcileTimer?.invalidate()
        activeReconcileTimer = nil
    }

    /// Lightweight check that only re-evaluates window visibility for already-tracked
    /// auth PIDs, avoiding a full running-app enumeration on every timer tick.
    private func refreshActiveVisibility() {
        guard !isReconciling else { return }
        isReconciling = true
        defer { isReconciling = false }

        let trackedPIDs = detector.activeAuthPIDs
        guard !trackedPIDs.isEmpty else {
            reconcileAuthState()
            return
        }

        var anyVisible = false
        var activeAuthWindowBounds: CGRect?

        for pid in trackedPIDs {
            let visibility = windowVisibility(for: pid)
            if visibility.isVisible {
                anyVisible = true
                if activeAuthWindowBounds == nil {
                    activeAuthWindowBounds = visibility.bounds
                }
            }
        }

        if !anyVisible {
            // Window dismissed — do a full reconcile to clean up state
            reconcileAuthState()
            return
        }

        emitAuthWindowBounds(activeAuthWindowBounds)
    }

    private func syncPendingReconcileTimer(
        hasInvisibleStateTriggerCandidate: Bool,
        state: AuthState
    ) {
        switch state {
        case .authInProgress:
            stopPendingReconcileTimer()
        case .idle:
            if hasInvisibleStateTriggerCandidate {
                startPendingReconcileTimerIfNeeded()
            } else {
                stopPendingReconcileTimer()
            }
        }
    }

    private func startPendingReconcileTimerIfNeeded() {
        guard pendingReconcileTimer == nil else {
            return
        }

        let timer = Timer(timeInterval: pendingReconcileInterval, repeats: true) { [weak self] _ in
            self?.reconcileAuthState()
        }
        RunLoop.main.add(timer, forMode: .common)
        pendingReconcileTimer = timer
        logDebug("Started pending reconcile timer at \(pendingReconcileInterval)s interval.")
    }

    private func stopPendingReconcileTimer() {
        if pendingReconcileTimer != nil {
            logDebug("Stopped pending reconcile timer.")
        }
        pendingReconcileTimer?.invalidate()
        pendingReconcileTimer = nil
    }

    private func discoverObservedApplications() -> [ObservedApplication] {
        var appsByPID: [pid_t: NSRunningApplication] = [:]

        for app in workspace.runningApplications {
            appsByPID[app.processIdentifier] = app
        }

        for bundleIdentifier in AuthProcessDetector.stateTriggerBundleIdentifiers {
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
        accessibilityTrusted = AXIsProcessTrusted()
        guard !accessibilityTrusted else {
            return
        }

        let defaults = UserDefaults.standard
        let hasPromptedBefore = defaults.bool(forKey: DefaultsKey.didPromptForAccessibility)
        guard !hasPromptedBefore else {
            return
        }

        let options: CFDictionary = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        accessibilityTrusted = AXIsProcessTrustedWithOptions(options)
        defaults.set(true, forKey: DefaultsKey.didPromptForAccessibility)
    }

    private func refreshAccessibilityTrust() {
        let updated = AXIsProcessTrusted()
        if updated != accessibilityTrusted {
            accessibilityTrusted = updated
            logDebug("Accessibility trust changed to \(updated)")
            emitAccessibilityTrust()
        }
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
            logDebug("AXObserverCreate failed for pid=\(pid) result=\(result.rawValue)")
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
            let addResult = AXObserverAddNotification(observer, appElement, notification, refcon)
            if addResult != .success {
                logDebug("AXObserverAddNotification failed pid=\(pid) notification=\(notification) result=\(addResult.rawValue)")
            }
        }

        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        axObservers[pid] = observer
        logDebug("Attached AX observer for pid=\(pid)")
    }

    private func detachAXObserver(for pid: pid_t) {
        guard let observer = axObservers.removeValue(forKey: pid) else {
            return
        }

        CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        logDebug("Detached AX observer for pid=\(pid)")
    }

    private func removeAllAXObservers() {
        for pid in Array(axObservers.keys) {
            detachAXObserver(for: pid)
        }
    }

    private struct WindowVisibility {
        let isVisible: Bool
        let bounds: CGRect?
    }

    private func windowVisibility(for pid: pid_t) -> WindowVisibility {
        let onScreen = onScreenWindowInfo(for: pid)

        if accessibilityTrusted {
            let axVisible = hasVisibleAXWindow(for: pid)
            logDebug(
                "Visibility pid=\(pid) source=AX+CoreGraphics axVisible=\(axVisible) coreGraphicsAvailable=\(onScreen.isAvailable) hasOnScreenBounds=\(onScreen.bounds != nil)"
            )
            guard axVisible else {
                return WindowVisibility(isVisible: false, bounds: nil)
            }
            return WindowVisibility(isVisible: true, bounds: onScreen.bounds)
        }

        if onScreen.isAvailable, let bounds = onScreen.bounds {
            logDebug("Visibility pid=\(pid) source=CoreGraphics onScreenVisible=true")
            return WindowVisibility(isVisible: true, bounds: bounds)
        }

        if onScreen.isAvailable {
            logDebug("Visibility pid=\(pid) source=CoreGraphics onScreenVisible=false")
            return WindowVisibility(isVisible: false, bounds: nil)
        }

        logDebug("Visibility pid=\(pid) source=fallback visible=false (no CoreGraphics data and AX untrusted)")
        return WindowVisibility(isVisible: false, bounds: nil)
    }

    private func hasVisibleAXWindow(for pid: pid_t) -> Bool {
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

    private struct OnScreenWindowInfo {
        let isAvailable: Bool
        let bounds: CGRect?
    }

    private func onScreenWindowInfo(for pid: pid_t) -> OnScreenWindowInfo {
        guard let windowInfoList = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements],
            kCGNullWindowID
        ) as? [[String: Any]] else {
            return OnScreenWindowInfo(isAvailable: false, bounds: nil)
        }

        for windowInfo in windowInfoList {
            guard let ownerPID = windowInfo[kCGWindowOwnerPID as String] as? NSNumber,
                  ownerPID.int32Value == pid else {
                continue
            }

            let alpha = (windowInfo[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1.0
            if alpha <= 0.01 {
                continue
            }

            if let boundsDict = windowInfo[kCGWindowBounds as String] as? NSDictionary {
                var bounds = CGRect.zero
                if CGRectMakeWithDictionaryRepresentation(boundsDict, &bounds),
                   bounds.width > 1, bounds.height > 1 {
                    return OnScreenWindowInfo(isAvailable: true, bounds: bounds)
                }
            }
        }

        return OnScreenWindowInfo(isAvailable: true, bounds: nil)
    }

    private func copyAXValue(from element: AXUIElement, attribute: CFString) -> CFTypeRef? {
        var value: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(element, attribute, &value)
        guard result == .success else {
            return nil
        }
        return value
    }

    private func logDebug(_ message: String) {
        let envEnabled = ProcessInfo.processInfo.environment["AUTH_TRUST_DEBUG"] == "1"
        let defaultsEnabled = UserDefaults.standard.bool(forKey: "debugLogging")
        guard envEnabled || defaultsEnabled else {
            return
        }
        logger.debug("\(message, privacy: .public)")
    }
}

private let axObserverCallback: AXObserverCallback = { _, _, _, refcon in
    guard let refcon else {
        return
    }

    let monitor = Unmanaged<AuthProcessMonitor>.fromOpaque(refcon).takeUnretainedValue()
    monitor.reconcileAuthState()
}
