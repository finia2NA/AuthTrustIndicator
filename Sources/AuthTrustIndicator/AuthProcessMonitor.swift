import AppKit
import AuthTrustCore

final class AuthProcessMonitor {
    typealias StateChangeHandler = (AuthState) -> Void

    var onStateChange: StateChangeHandler?

    private let workspace = NSWorkspace.shared
    private let detector = AuthProcessDetector()
    private var launchObserver: NSObjectProtocol?
    private var terminateObserver: NSObjectProtocol?

    func start() {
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
            self?.handleLaunch(app)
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

        seedFromRunningApplications()
        emitState()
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

        detector.reset()
        emitState()
    }

    private func handleLaunch(_ app: NSRunningApplication) {
        guard let observed = observedApplication(from: app) else {
            return
        }

        if detector.handleLaunch(observed) {
            emitState()
        }
    }

    private func handleTermination(_ app: NSRunningApplication) {
        if detector.handleTermination(pid: app.processIdentifier) {
            emitState()
        }
    }

    private func seedFromRunningApplications() {
        let observed = workspace.runningApplications.compactMap(observedApplication(from:))
        detector.seed(with: observed)
    }

    private func emitState() {
        onStateChange?(detector.currentState)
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
}
