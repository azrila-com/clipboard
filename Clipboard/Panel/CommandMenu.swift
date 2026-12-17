import AppKit

struct Command {
    var title: String
    var symbol: String?
    var image: NSImage?
    var keys: Keys?
    var detail: String?
    var isDestructive = false
    var run: () -> Void = {}
    var page: (() -> Page)?
}

struct Page {
    var title: String?
    var placeholder = "Search for actions…"
    var sections: [[Command]]
}

final class CommandMenu: NSView, NSTableViewDataSource, NSTableViewDelegate, NSTextFieldDelegate {
    enum Anchor {
        case top, bottom
    }

    private enum Item {
        case command(Command)
        case separator

        var command: Command? {
            if case .command(let command) = self { command } else { nil }
        }
    }

    private static let rowHeight: CGFloat = 32
    private static let fieldHeight: CGFloat = 40
    private static let titleHeight: CGFloat = 32

    private let glass = NSGlassEffectView()
    private let content = Backing()
    private let heading = NSTextField.label(size: 12, weight: .medium, color: .secondaryLabelColor)
    private let search = NSTextField()
    private let scroll = NSScrollView()
    private let table = NSTableView()
    private let upper = Hairline()
    private let lower = Hairline()
    private var pages: [Page] = []
    private var items: [Item] = []
    private var anchor = Anchor.bottom
    private var width: CGFloat = 350

    var onClose: (() -> Void)?

    var isOpen: Bool { !isHidden }

    init() {
        super.init(frame: .zero)
        isHidden = true

        search.isBordered = false
        search.drawsBackground = false
        search.focusRingType = .none
        search.font = .systemFont(ofSize: 13)
        search.delegate = self
        search.cell?.isScrollable = true
        search.cell?.usesSingleLineMode = true

        table.addTableColumn(NSTableColumn(identifier: .init("command")))
        table.headerView = nil
        table.style = .plain
        table.backgroundColor = .clear
        table.intercellSpacing = .zero
        table.focusRingType = .none
        table.refusesFirstResponder = true
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.action = #selector(click)

        scroll.documentView = table
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.automaticallyAdjustsContentInsets = false
        scroll.contentInsets = NSEdgeInsets(top: 5, left: 0, bottom: 5, right: 0)

        content.addSubview(heading)
        content.addSubview(upper)
        content.addSubview(scroll)
        content.addSubview(lower)
        content.addSubview(search)

        glass.cornerRadius = Backing.radius
        glass.contentView = content
        addSubview(glass)

        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeAlways, .inVisibleRect], owner: self))
    }

    required init?(coder: NSCoder) { nil }

    override var isFlipped: Bool { true }

    func open(_ page: Page, anchor: Anchor, width: CGFloat = 350) {
        self.anchor = anchor
        self.width = width
        pages = [page]
        isHidden = false

        show()
        window?.makeFirstResponder(search)
    }

    func close() {
        guard isOpen else { return }

        isHidden = true
        pages = []
        onClose?()
    }

    func handle(_ event: NSEvent) -> Bool {
        let keys = Keys(event)

        switch keys {
        case Keys("↓"): move(by: 1)
        case Keys("↑"): move(by: -1)
        case Keys("↵"): perform(table.selectedRow)
        case Keys("esc"): back()
        default:
            guard let command = pages.first?.sections.joined().first(where: { $0.keys == keys }) else { return false }
            perform(command)
        }

        return true
    }

    private func show() {
        guard let page = pages.last else { return }

        search.stringValue = ""
        search.placeholderString = page.placeholder
        heading.stringValue = page.title ?? ""
        filter()
    }

    private func filter() {
        guard let page = pages.last else { return }

        let query = search.stringValue.folded

        if query.isEmpty {
            items = Array(page.sections.filter { !$0.isEmpty }.map { $0.map(Item.command) }.joined(separator: [.separator]))
        } else {
            items = page.sections.joined().filter { $0.title.folded.contains(query) }.map(Item.command)
        }

        table.reloadData()
        if let first = items.firstIndex(where: { $0.command != nil }) { select(first) }
        needsLayout = true
    }

    private func back() {
        if !search.stringValue.isEmpty {
            search.stringValue = ""
            filter()
        } else if pages.count > 1 {
            pages.removeLast()
            show()
        } else {
            close()
        }
    }

    private func move(by step: Int) {
        var row = table.selectedRow + step

        while items.indices.contains(row), items[row].command == nil {
            row += step
        }

        guard items.indices.contains(row) else { return }
        select(row)
    }

    private func select(_ row: Int) {
        table.selectRowIndexes([row], byExtendingSelection: false)
        table.scrollRowToVisible(row)
    }

    private func perform(_ row: Int) {
        guard items.indices.contains(row), let command = items[row].command else { return }
        perform(command)
    }

    private func perform(_ command: Command) {
        if let page = command.page {
            pages.append(page())
            show()
        } else {
            close()
            command.run()
        }
    }

    @objc private func click() {
        perform(table.clickedRow)
    }

    override func layout() {
        super.layout()

        let hasTitle = pages.last?.title != nil
        let rows = items.reduce(CGFloat(10)) { $0 + ($1.command == nil ? 9 : CommandMenu.rowHeight) }
        let chrome = CommandMenu.fieldHeight + (hasTitle ? CommandMenu.titleHeight : 0)
        let height = min(rows + chrome, bounds.height - 16)
        let list = height - chrome

        glass.frame = NSRect(
            x: bounds.width - width - 8,
            y: anchor == .top ? 8 : bounds.height - height - 8,
            width: width,
            height: height
        )
        content.frame = glass.bounds

        let top = content.bounds.height
        heading.isHidden = !hasTitle
        upper.isHidden = !hasTitle && anchor == .bottom
        heading.frame = NSRect(x: 14, y: top - 24, width: width - 28, height: 16)

        if anchor == .top {
            search.frame = NSRect(x: 14, y: top - 29, width: width - 28, height: 18)
            upper.frame = NSRect(x: 0, y: top - CommandMenu.fieldHeight, width: width, height: 1)
            scroll.frame = NSRect(x: 0, y: 0, width: width, height: list)
            lower.isHidden = true
        } else {
            upper.frame = NSRect(x: 0, y: top - CommandMenu.titleHeight, width: width, height: 1)
            scroll.frame = NSRect(x: 0, y: CommandMenu.fieldHeight, width: width, height: list)
            lower.frame = NSRect(x: 0, y: CommandMenu.fieldHeight - 1, width: width, height: 1)
            lower.isHidden = false
            search.frame = NSRect(x: 14, y: 11, width: width - 28, height: 18)
        }
    }

    override func mouseDown(with event: NSEvent) {
        guard !glass.frame.contains(convert(event.locationInWindow, from: nil)) else { return }
        close()
    }

    override func mouseMoved(with event: NSEvent) {
        let row = table.row(at: table.convert(event.locationInWindow, from: nil))
        guard items.indices.contains(row), items[row].command != nil, row != table.selectedRow else { return }

        table.selectRowIndexes([row], byExtendingSelection: false)
    }

    func controlTextDidChange(_ notification: Notification) {
        filter()
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        items.count
    }

    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
        items[row].command == nil ? 9 : CommandMenu.rowHeight
    }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
        items[row].command != nil
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        tableView.makeView(withIdentifier: RowView.identifier, owner: nil) as? RowView ?? RowView()
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard let command = items[row].command else {
            return tableView.makeView(withIdentifier: SeparatorCell.identifier, owner: nil) as? SeparatorCell ?? SeparatorCell()
        }

        let cell = tableView.makeView(withIdentifier: CommandCell.identifier, owner: nil) as? CommandCell ?? CommandCell()
        cell.show(command)
        return cell
    }
}

private final class Backing: NSView {
    static let radius: CGFloat = 14

    override func draw(_ dirtyRect: NSRect) {
        NSColor.windowBackgroundColor.withAlphaComponent(0.86).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: Backing.radius, yRadius: Backing.radius).fill()
    }
}

private final class SeparatorCell: NSTableCellView {
    static let identifier = NSUserInterfaceItemIdentifier("separator")

    init() {
        super.init(frame: .zero)
        identifier = SeparatorCell.identifier

        let line = Hairline(.horizontal)
        addSubviews(line)
        NSLayoutConstraint.activate([
            line.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            line.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            line.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    required init?(coder: NSCoder) { nil }
}

private final class CommandCell: NSTableCellView {
    static let identifier = NSUserInterfaceItemIdentifier("command")

    private let icon = NSImageView()
    private let title = NSTextField.label()
    private let detail = NSTextField.label(size: 11, color: .secondaryLabelColor)
    private let keys = KeysView(nil)
    private let chevron = NSImageView(image: .symbol("chevron.right", size: 10, weight: .semibold)!)

    init() {
        super.init(frame: .zero)
        identifier = CommandCell.identifier

        icon.imageScaling = .scaleProportionallyDown
        chevron.contentTintColor = .tertiaryLabelColor
        detail.lineBreakMode = .byTruncatingMiddle
        detail.alignment = .right
        title.setContentCompressionResistancePriority(.required, for: .horizontal)
        detail.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let trailing = NSStackView(views: [detail, keys, chevron])
        trailing.spacing = 6

        addSubviews(icon, title, trailing)
        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Style.inset + 8),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 18),
            icon.heightAnchor.constraint(equalToConstant: 18),
            title.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 9),
            title.centerYAnchor.constraint(equalTo: centerYAnchor),
            trailing.leadingAnchor.constraint(greaterThanOrEqualTo: title.trailingAnchor, constant: 12),
            trailing.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -(Style.inset + 8)),
            trailing.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    required init?(coder: NSCoder) { nil }

    func show(_ command: Command) {
        let color: NSColor = command.isDestructive ? .systemRed : .labelColor

        icon.image = command.image ?? command.symbol.flatMap { .symbol($0, size: 13) }
        icon.contentTintColor = command.isDestructive ? .systemRed : .secondaryLabelColor
        title.stringValue = command.title
        title.textColor = color
        detail.stringValue = command.detail ?? ""
        detail.isHidden = command.detail == nil
        keys.symbols = command.keys?.symbols ?? []
        keys.isHidden = command.keys == nil
        chevron.isHidden = command.page == nil || command.keys != nil

        setAccessibilityLabel(command.title)
    }
}
