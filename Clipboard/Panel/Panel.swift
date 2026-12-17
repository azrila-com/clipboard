import AppKit
import Quartz

final class Panel: NSPanel, QLPreviewPanelDataSource {
    static let size = NSSize(width: 750, height: 475)

    var previewItems: [URL] = []
    var onPreviewEnd: (() -> Void)?

    init() {
        super.init(
            contentRect: NSRect(origin: .zero, size: Panel.size),
            styleMask: [.titled, .fullSizeContentView, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )

        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isMovable = false
        isFloatingPanel = true
        level = .floating
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        hidesOnDeactivate = false
        animationBehavior = .none

        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            standardWindowButton(button)?.isHidden = true
        }

        let backdrop = NSVisualEffectView()
        backdrop.material = .sidebar
        backdrop.blendingMode = .behindWindow
        backdrop.state = .active
        contentView = backdrop
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    nonisolated override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool {
        MainActor.assumeIsolated { !previewItems.isEmpty }
    }

    nonisolated override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) {
        MainActor.assumeIsolated { QLPreviewPanel.shared().dataSource = self }
    }

    nonisolated override func endPreviewPanelControl(_ panel: QLPreviewPanel!) {
        MainActor.assumeIsolated {
            previewItems = []
            onPreviewEnd?()
        }
    }

    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int {
        previewItems.count
    }

    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> (any QLPreviewItem)! {
        previewItems[index] as NSURL
    }

    func place() {
        guard let visible = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame else { return }

        let size = NSSize(width: min(Panel.size.width, visible.width - 32), height: min(Panel.size.height, visible.height - 32))
        let origin = NSPoint(x: visible.midX - size.width / 2, y: visible.minY + (visible.height - size.height) * 0.62)

        setFrame(NSRect(origin: origin, size: size), display: false)
    }
}
