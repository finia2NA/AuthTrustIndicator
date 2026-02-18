import AppKit

final class AuthWindowHighlighter {
    var isEnabled: Bool = true {
        didSet {
            guard isEnabled != oldValue else { return }
            refreshOverlay()
        }
    }

    private var latestWindowBounds: CGRect?
    private var overlayWindow: OverlayPanel?

    func update(windowBounds: CGRect?) {
        latestWindowBounds = windowBounds
        refreshOverlay()
    }

    private func refreshOverlay() {
        guard isEnabled,
              let bounds = latestWindowBounds,
              let appKitFrame = appKitFrame(fromGlobalTopLeftRect: bounds) else {
            hideOverlay()
            return
        }

        let frame = appKitFrame.insetBy(dx: -3, dy: -3).integral
        let window = ensureOverlayWindow()
        window.setFrame(frame, display: true)
        window.orderFrontRegardless()
    }

    private func hideOverlay() {
        overlayWindow?.orderOut(nil)
    }

    private func ensureOverlayWindow() -> OverlayPanel {
        if let overlayWindow {
            return overlayWindow
        }

        let window = OverlayPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.hidesOnDeactivate = false
        window.ignoresMouseEvents = true
        window.level = .screenSaver
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]

        let outlineView = OutlineView(frame: .zero)
        outlineView.autoresizingMask = [.width, .height]
        window.contentView = outlineView

        self.overlayWindow = window
        return window
    }

    // CGWindow bounds use a top-left global coordinate space. Convert to AppKit's bottom-left space.
    private func appKitFrame(fromGlobalTopLeftRect rect: CGRect) -> CGRect? {
        guard !NSScreen.screens.isEmpty else {
            return nil
        }

        let globalTop = NSScreen.screens.map { $0.frame.maxY }.max() ?? rect.maxY
        let appKitY = globalTop - rect.origin.y - rect.height

        return CGRect(
            x: rect.origin.x,
            y: appKitY,
            width: rect.width,
            height: rect.height
        )
    }
}

private final class OverlayPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

private final class OutlineView: NSView {
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        layer?.borderColor = NSColor.systemGreen.withAlphaComponent(0.95).cgColor
        layer?.borderWidth = 3
        layer?.cornerRadius = 8
    }

    required init?(coder: NSCoder) {
        nil
    }
}
