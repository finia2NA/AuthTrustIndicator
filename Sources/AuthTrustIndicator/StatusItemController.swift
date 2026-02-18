import AppKit

final class StatusItemController: NSObject {
    private enum DefaultsKey {
        static let showIconWhenIdle = "showIconWhenIdle"
        static let highlightAuthWindow = "highlightAuthWindow"
    }

    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let menu = NSMenu()
    private let stateMenuItem = NSMenuItem(title: "State: Idle", action: nil, keyEquivalent: "")
    private let showIconWhenIdleMenuItem = NSMenuItem(
        title: "Show icon when idle",
        action: #selector(toggleShowIconWhenIdle),
        keyEquivalent: ""
    )
    private let highlightAuthWindowMenuItem = NSMenuItem(
        title: "Highlight auth window",
        action: #selector(toggleHighlightAuthWindow),
        keyEquivalent: ""
    )
    private let launchAtLoginMenuItem = NSMenuItem(
        title: "Launch at login",
        action: #selector(toggleLaunchAtLogin),
        keyEquivalent: ""
    )
    private let defaults = UserDefaults.standard
    private let launchAtLoginManager = LaunchAtLoginManager()
    private var currentState: AuthState = .idle
    private var highlightAuthWindowChangeHandler: ((Bool) -> Void)?

    private var showIconWhenIdle: Bool {
        get {
            if defaults.object(forKey: DefaultsKey.showIconWhenIdle) == nil {
                return true
            }
            return defaults.bool(forKey: DefaultsKey.showIconWhenIdle)
        }
        set {
            defaults.set(newValue, forKey: DefaultsKey.showIconWhenIdle)
        }
    }

    private var highlightAuthWindow: Bool {
        get {
            if defaults.object(forKey: DefaultsKey.highlightAuthWindow) == nil {
                return true
            }
            return defaults.bool(forKey: DefaultsKey.highlightAuthWindow)
        }
        set {
            defaults.set(newValue, forKey: DefaultsKey.highlightAuthWindow)
        }
    }

    override init() {
        super.init()
        configureMenu()
        update(state: .idle)
    }

    func update(state: AuthState) {
        currentState = state
        applyStateToStatusItem()
    }

    func setHighlightAuthWindowChangeHandler(_ handler: @escaping (Bool) -> Void) {
        highlightAuthWindowChangeHandler = handler
        handler(highlightAuthWindow)
    }

    private func applyStateToStatusItem() {
        let shouldBeVisible: Bool

        switch currentState {
        case .idle:
            shouldBeVisible = showIconWhenIdle
        case .authInProgress:
            shouldBeVisible = true
        }

        statusItem.isVisible = shouldBeVisible
        stateMenuItem.title = stateDescription(for: currentState)

        guard shouldBeVisible, let button = statusItem.button else {
            return
        }

        switch currentState {
        case .idle:
            button.image = indicatorImage(color: .systemGray)
            button.toolTip = "No trusted authentication process detected"
        case .authInProgress(let pid):
            button.image = indicatorImage(color: .systemGreen)
            button.toolTip = "Trusted authentication process active (PID: \(pid))"
        }

        button.imagePosition = .imageOnly
        button.imageScaling = .scaleProportionallyDown
    }

    private func stateDescription(for state: AuthState) -> String {
        switch state {
        case .idle:
            return "State: Idle"
        case .authInProgress(let pid):
            return "State: Legitimate auth in progress (PID: \(pid))"
        }
    }

    private func configureMenu() {
        menu.autoenablesItems = false
        stateMenuItem.isEnabled = false
        menu.addItem(stateMenuItem)
        showIconWhenIdleMenuItem.target = self
        menu.addItem(showIconWhenIdleMenuItem)
        highlightAuthWindowMenuItem.target = self
        menu.addItem(highlightAuthWindowMenuItem)
        launchAtLoginMenuItem.target = self
        menu.addItem(launchAtLoginMenuItem)
        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
        syncShowIconWhenIdleMenuItem()
        syncHighlightAuthWindowMenuItem()
        syncLaunchAtLoginMenuItem()
    }

    @objc private func toggleShowIconWhenIdle() {
        showIconWhenIdle.toggle()
        syncShowIconWhenIdleMenuItem()
        applyStateToStatusItem()
    }

    private func syncShowIconWhenIdleMenuItem() {
        showIconWhenIdleMenuItem.state = showIconWhenIdle ? .on : .off
    }

    @objc private func toggleHighlightAuthWindow() {
        highlightAuthWindow.toggle()
        syncHighlightAuthWindowMenuItem()
        highlightAuthWindowChangeHandler?(highlightAuthWindow)
    }

    private func syncHighlightAuthWindowMenuItem() {
        highlightAuthWindowMenuItem.state = highlightAuthWindow ? .on : .off
    }

    @objc private func toggleLaunchAtLogin() {
        guard launchAtLoginManager.isSupported else {
            NSSound.beep()
            return
        }

        let nextValue = !launchAtLoginManager.isEnabled
        do {
            try launchAtLoginManager.setEnabled(nextValue)
        } catch {
            NSLog("Failed to update launch-at-login preference: \(error.localizedDescription)")
            NSSound.beep()
        }

        syncLaunchAtLoginMenuItem()
    }

    private func syncLaunchAtLoginMenuItem() {
        launchAtLoginMenuItem.state = launchAtLoginManager.isEnabled ? .on : .off
        launchAtLoginMenuItem.isEnabled = launchAtLoginManager.isSupported
    }

    @objc private func quit() {
        NSApplication.shared.terminate(nil)
    }

    private func indicatorImage(color: NSColor) -> NSImage {
        let size = NSSize(width: 14, height: 14)
        let image = NSImage(size: size)

        image.lockFocus()
        let dotRect = NSRect(origin: .zero, size: size).insetBy(dx: 2, dy: 2)

        color.setFill()
        NSBezierPath(ovalIn: dotRect).fill()

        NSColor.black.withAlphaComponent(0.15).setStroke()
        let stroke = NSBezierPath(ovalIn: dotRect)
        stroke.lineWidth = 0.8
        stroke.stroke()

        image.unlockFocus()
        image.isTemplate = false

        return image
    }
}
