import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let monitor = AuthProcessMonitor()
    private let statusItemController = StatusItemController()
    private let authWindowHighlighter = AuthWindowHighlighter()

    func applicationDidFinishLaunching(_ notification: Notification) {
        monitor.onStateChange = { [weak self] state in
            self?.statusItemController.update(state: state)
        }
        monitor.onAccessibilityTrustChange = { [weak self] isTrusted in
            self?.statusItemController.updateAccessibilityPermission(granted: isTrusted)
        }
        monitor.onAuthWindowBoundsChange = { [weak self] bounds in
            self?.authWindowHighlighter.update(windowBounds: bounds)
        }
        statusItemController.setHighlightAuthWindowChangeHandler { [weak self] enabled in
            self?.authWindowHighlighter.isEnabled = enabled
        }
        monitor.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        authWindowHighlighter.update(windowBounds: nil)
        monitor.stop()
    }
}
