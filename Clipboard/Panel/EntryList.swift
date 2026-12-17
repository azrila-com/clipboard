import AppKit

enum Row {
    case section(String)
    case entry(UUID)

    var id: UUID? {
        if case .entry(let id) = self { id } else { nil }
    }
}

final class EntryList: NSScrollView, NSTableViewDataSource, NSTableViewDelegate {
    private let table = Table()
    private let history: History
    private let thumbnails = NSCache<NSUUID, NSImage>()
    private var rows: [Row] = []
    private var numbers: [UUID: Int] = [:]
    private var query = ""
    private var isLoading = false

    var showsNumbers = false {
        didSet {
            guard showsNumbers != oldValue else { return }
            table.enumerateAvailableRowViews { view, row in
                (view.view(atColumn: 0) as? EntryCell)?.showsKeys = self.showsNumbers
            }
        }
    }
    var onSelect: (() -> Void)?
    var onActivate: (() -> Void)?
    var onMenu: (() -> Void)?

    init(history: History) {
        self.history = history
        super.init(frame: .zero)

        table.addTableColumn(NSTableColumn(identifier: .init("entry")))
        table.headerView = nil
        table.style = .plain
        table.backgroundColor = .clear
        table.intercellSpacing = .zero
        table.focusRingType = .none
        table.refusesFirstResponder = true
        table.allowsEmptySelection = true
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.doubleAction = #selector(activate)
        table.onMenu = { [unowned self] row in
            guard rows[row].id != nil else { return }
            select(row)
            onMenu?()
        }

        documentView = table
        drawsBackground = false
        hasVerticalScroller = true
        automaticallyAdjustsContentInsets = false
        contentInsets = NSEdgeInsets(top: 4, left: 0, bottom: 6, right: 0)
    }

    required init?(coder: NSCoder) { nil }

    var selected: UUID? {
        table.selectedRow >= 0 ? rows[table.selectedRow].id : nil
    }

    var entries: [UUID] {
        rows.compactMap(\.id)
    }

    func show(_ rows: [Row], query: String, selecting id: UUID?) {
        self.rows = rows
        self.query = query
        numbers = Dictionary(uniqueKeysWithValues: rows.lazy.compactMap(\.id).prefix(10).enumerated().map { ($1, $0) })

        isLoading = true
        table.deselectAll(nil)
        table.reloadData()
        if let row = rows.firstIndex(where: { $0.id == id && id != nil }) { select(row) }
        isLoading = false
    }

    func move(by step: Int) {
        var row = table.selectedRow + step

        while rows.indices.contains(row), rows[row].id == nil {
            row += step
        }

        guard rows.indices.contains(row) else { return }
        select(row)
    }

    func neighbor(of id: UUID) -> UUID? {
        let ids = entries
        guard let index = ids.firstIndex(of: id) else { return nil }

        return index + 1 < ids.count ? ids[index + 1] : index > 0 ? ids[index - 1] : nil
    }

    private func select(_ row: Int) {
        table.selectRowIndexes([row], byExtendingSelection: false)
        table.scrollRowToVisible(row == 1 ? 0 : row)
    }

    @objc private func activate() {
        guard table.clickedRow >= 0, rows[table.clickedRow].id != nil else { return }
        onActivate?()
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        rows.count
    }

    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
        rows[row].id == nil ? Style.sectionHeight : Style.rowHeight
    }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
        rows[row].id != nil
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        tableView.makeView(withIdentifier: RowView.identifier, owner: nil) as? RowView ?? RowView()
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard !isLoading else { return }
        onSelect?()
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        switch rows[row] {
        case .section(let title):
            let cell = tableView.makeView(withIdentifier: SectionCell.identifier, owner: nil) as? SectionCell ?? SectionCell()
            cell.title.stringValue = title
            return cell

        case .entry(let id):
            let cell = tableView.makeView(withIdentifier: EntryCell.identifier, owner: nil) as? EntryCell ?? EntryCell()
            guard let entry = history[id] else { return cell }

            cell.show(entry, title: history.title(of: id), query: query)
            cell.keys.symbols = numbers[id].map { ["⌘", "\(($0 + 1) % 10)"] } ?? []
            cell.showsKeys = showsNumbers
            if entry.kind == .image { loadThumbnail(of: id, into: cell) }
            return cell
        }
    }

    private func loadThumbnail(of id: UUID, into cell: EntryCell) {
        if let image = thumbnails.object(forKey: id as NSUUID) {
            cell.icon.image = image
            return
        }

        Task {
            guard let data = await history.blob(id, Draft.thumbnail), let image = NSImage(data: data) else { return }

            thumbnails.setObject(image, forKey: id as NSUUID)
            if cell.id == id { cell.icon.image = image }
        }
    }
}

private final class Table: NSTableView {
    var onMenu: ((Int) -> Void)?

    override func menu(for event: NSEvent) -> NSMenu? {
        let row = row(at: convert(event.locationInWindow, from: nil))
        if row >= 0 { onMenu?(row) }
        return nil
    }
}

final class RowView: NSTableRowView {
    static let identifier = NSUserInterfaceItemIdentifier("row")

    init() {
        super.init(frame: .zero)
        identifier = RowView.identifier
    }

    required init?(coder: NSCoder) { nil }

    override var isEmphasized: Bool {
        get { false }
        set {}
    }

    override func drawSelection(in dirtyRect: NSRect) {
        Style.fill.setFill()
        NSBezierPath(roundedRect: bounds.insetBy(dx: Style.inset, dy: 1), xRadius: 8, yRadius: 8).fill()
    }
}

private final class SectionCell: NSTableCellView {
    static let identifier = NSUserInterfaceItemIdentifier("section")
    let title = NSTextField.label(size: 11, weight: .medium, color: .tertiaryLabelColor)

    init() {
        super.init(frame: .zero)
        identifier = SectionCell.identifier
        addSubview(title)
    }

    required init?(coder: NSCoder) { nil }

    override func layout() {
        super.layout()
        title.frame = NSRect(x: Style.inset + 8, y: 5, width: bounds.width - 2 * (Style.inset + 8), height: 14)
    }
}

final class EntryCell: NSTableCellView {
    static let identifier = NSUserInterfaceItemIdentifier("entry")

    let icon = NSImageView()
    let title = NSTextField.label()
    let keys = KeysView(nil)
    private(set) var id: UUID?

    var showsKeys = false {
        didSet {
            keys.isHidden = !showsKeys
            needsLayout = true
        }
    }

    init() {
        super.init(frame: .zero)
        identifier = EntryCell.identifier

        icon.imageScaling = .scaleProportionallyDown
        icon.contentTintColor = .secondaryLabelColor
        title.maximumNumberOfLines = 1
        title.cell?.usesSingleLineMode = true
        keys.isHidden = true

        addSubview(icon)
        addSubview(title)
        addSubview(keys)
    }

    required init?(coder: NSCoder) { nil }

    override func layout() {
        super.layout()

        let edge = Style.inset + 8
        let hint = keys.intrinsicContentSize
        let trailing = showsKeys ? bounds.width - edge - hint.width - 8 : bounds.width - edge

        icon.frame = NSRect(x: edge, y: (bounds.height - 22) / 2, width: 22, height: 22)
        keys.frame = NSRect(x: bounds.width - edge - hint.width, y: (bounds.height - hint.height) / 2, width: hint.width, height: hint.height)
        title.frame = NSRect(x: icon.frame.maxX + 10, y: (bounds.height - 17) / 2, width: max(trailing - icon.frame.maxX - 10, 0), height: 17)
    }

    func show(_ entry: Entry, title text: String, query: String) {
        id = entry.id
        icon.image = entry.icon
        title.attributedStringValue = text.highlighted(query, font: title.font!)

        setAccessibilityLabel("\(text), \(entry.kind.label)\(entry.isPinned ? ", pinned" : "")")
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
