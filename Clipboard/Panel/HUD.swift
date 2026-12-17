import AppKit

enum HUD {
    private static var window: NSPanel?
    private static var dismissal: DispatchWorkItem?

    static func show(_ message: String) {
        dismissal?.cancel()
        window?.orderOut(nil)

        let label = NSTextField.label(message, size: 13, weight: .medium)
        label.lineBreakMode = .byClipping
        label.sizeToFit()

        let text = label.frame.size
        let size = NSSize(width: text.width + 40, height: 36)

        let content = NSView(frame: NSRect(origin: .zero, size: size))
        label.frame = NSRect(x: 20, y: (size.height - text.height) / 2, width: text.width, height: text.height)
        content.addSubview(label)

        let glass = NSGlassEffectView(frame: content.frame)
        glass.cornerRadius = size.height / 2
        glass.contentView = content

        let panel = NSPanel(contentRect: content.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = glass
        panel.setContentSize(size)

        if let visible = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: visible.midX - size.width / 2, y: visible.minY + 96))
        }

        panel.orderFrontRegardless()
        window = panel
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [.announcement: message])

        let dismissal = DispatchWorkItem {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.2
                panel.animator().alphaValue = 0
            } completionHandler: {
                MainActor.assumeIsolated { panel.orderOut(nil) }
            }
        }
        self.dismissal = dismissal
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4, execute: dismissal)
    }
}
