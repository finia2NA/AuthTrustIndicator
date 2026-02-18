import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let monitor = AuthProcessMonitor()
    private let statusItemController = StatusItemController()

    func applicationDidFinishLaunching(_ notification: Notification) {
        monitor.onStateChange = { [weak self] state in
            self?.statusItemController.update(state: state)
        }
        monitor.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        monitor.stop()
    }
}
