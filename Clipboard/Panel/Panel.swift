import AppBase
import AppKit
import Quartz

final class Panel: SearchPanel, QLPreviewPanelDataSource {
    var previewItems: [URL] = []
    var onPreviewEnd: (() -> Void)?

    override init(header: SearchHeader, footer: ActionFooter) {
        super.init(header: header, footer: footer)

        level = .floating
    }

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
}
