import AppKit

private func shouldExitForExistingInstance() -> Bool {
    guard let bundleIdentifier = Bundle.main.bundleIdentifier else {
        return false
    }

    let currentPID = ProcessInfo.processInfo.processIdentifier
    let matchingApps = NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier)
    return matchingApps.contains { $0.processIdentifier != currentPID }
}

if shouldExitForExistingInstance() {
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()

app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
