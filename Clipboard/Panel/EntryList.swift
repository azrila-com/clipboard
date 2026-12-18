import AppBase
import AppKit

final class EntryList: ItemList<UUID> {
    private let history: History
    private let thumbnails = NSCache<NSUUID, NSImage>()
    private var numbers: [UUID: Int] = [:]
    private var query = ""

    var showsNumbers = false {
        didSet {
            guard showsNumbers != oldValue else { return }
            refresh()
        }
    }

    init(history: History) {
        self.history = history
        super.init()

        configure = { [unowned self] cell, id in show(id, in: cell) }
    }

    required init?(coder: NSCoder) { nil }

    var entries: [UUID] {
        rows.compactMap(\.item)
    }

    func show(_ rows: [ListRow<UUID>], query: String, selecting id: UUID?) {
        self.query = query
        numbers = Dictionary(uniqueKeysWithValues: rows.lazy.compactMap(\.item).prefix(10).enumerated().map { ($1, $0) })

        show(rows) { $0 == id }
    }

    func neighbor(of id: UUID) -> UUID? {
        let ids = entries
        guard let index = ids.firstIndex(of: id) else { return nil }

        return index + 1 < ids.count ? ids[index + 1] : index > 0 ? ids[index - 1] : nil
    }

    private func show(_ id: UUID, in cell: ItemCell) {
        guard let entry = history[id] else { return }

        let title = history.title(of: id)
        let number = showsNumbers ? numbers[id].map { ["⌘", "\(($0 + 1) % 10)"] } : nil
        let thumbnail = thumbnails.object(forKey: id as NSUUID)

        cell.show(title, icon: thumbnail ?? entry.icon, keys: number ?? [])
        cell.title.attributedStringValue = title.highlighted(query, font: cell.title.font!)
        cell.setAccessibilityLabel("\(title), \(entry.kind.label)\(entry.isPinned ? ", pinned" : "")")

        if entry.kind == .image, thumbnail == nil { loadThumbnail(of: id) }
    }

    private func loadThumbnail(of id: UUID) {
        Task {
            guard let data = await history.blob(id, Draft.thumbnail), let image = NSImage(data: data) else { return }

            thumbnails.setObject(image, forKey: id as NSUUID)
            refresh { $0 == id }
        }
    }
}

extension Entry {
    var icon: NSImage? {
        switch kind {
        case .text: .symbol("text.alignleft")
        case .link: .symbol("link")
        case .email: .symbol("at")
        case .image: .symbol("photo")
        case .color: text.flatMap(ColorValue.init).map { NSImage.swatch($0, size: NSSize(width: 16, height: 16), radius: 4) }
        case .file: NSWorkspace.shared.icon(forFile: files[0])
        case .files: .badge(files.count)
        }
    }
}

extension NSImage {
    static func swatch(_ color: ColorValue, size: NSSize, radius: CGFloat) -> NSImage {
        NSImage(size: size, flipped: false) { rect in
            let shape = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: radius, yRadius: radius)
            shape.addClip()

            if color.alpha < 1 {
                let side = max(4, rect.height / 12)
                NSColor.white.setFill()
                rect.fill()
                NSColor(white: 0.8, alpha: 1).setFill()

                for column in 0...Int(rect.width / side) {
                    for row in 0...Int(rect.height / side) where (column + row).isMultiple(of: 2) {
                        NSRect(x: CGFloat(column) * side, y: CGFloat(row) * side, width: side, height: side).fill()
                    }
                }
            }

            NSColor(srgbRed: color.red, green: color.green, blue: color.blue, alpha: color.alpha).setFill()
            rect.fill(using: .sourceOver)

            NSColor.labelColor.withAlphaComponent(0.15).setStroke()
            shape.stroke()
            return true
        }
    }

    static func badge(_ count: Int) -> NSImage {
        NSImage(size: NSSize(width: 22, height: 22), flipped: false) { rect in
            Style.keyFill.setFill()
            NSBezierPath(roundedRect: rect.insetBy(dx: 1, dy: 1), xRadius: 6, yRadius: 6).fill()

            let text = "\(count)" as NSString
            let attributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 11, weight: .semibold),
                .foregroundColor: Style.keyText,
            ]
            let size = text.size(withAttributes: attributes)
            text.draw(at: NSPoint(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2), withAttributes: attributes)
            return true
        }
    }
}
