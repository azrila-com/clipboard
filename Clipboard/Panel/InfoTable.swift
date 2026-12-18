import AppBase
import AppKit

struct Info {
    var label: String
    var value: String
    var icon: NSImage?
}

final class InfoTable: NSView {
    private static let rowHeight: CGFloat = 26
    private static let titleHeight: CGFloat = 28

    private let title = NSTextField.label("Information", size: 12, weight: .semibold, color: .secondaryLabelColor)
    private var rows: [InfoRow] = []

    var items: [Info] = [] {
        didSet {
            while rows.count < items.count {
                let row = InfoRow()
                row.isStriped = rows.count.isMultiple(of: 2)
                rows.append(row)
                addSubview(row)
            }

            for (index, row) in rows.enumerated() {
                row.isHidden = index >= items.count
                if index < items.count { row.show(items[index]) }
            }

            needsLayout = true
        }
    }

    var height: CGFloat {
        InfoTable.titleHeight + InfoTable.rowHeight * CGFloat(items.count)
    }

    init() {
        super.init(frame: .zero)
        addSubview(title)
    }

    required init?(coder: NSCoder) { nil }

    override var isFlipped: Bool { true }

    override func layout() {
        super.layout()

        title.frame = NSRect(x: 8, y: 4, width: bounds.width - 16, height: 16)

        for (index, row) in rows.enumerated() {
            row.frame = NSRect(
                x: 0,
                y: InfoTable.titleHeight + InfoTable.rowHeight * CGFloat(index),
                width: bounds.width,
                height: InfoTable.rowHeight
            )
        }
    }
}

private final class InfoRow: NSView {
    private let label = NSTextField.label(size: 12, color: .secondaryLabelColor)
    private let value = NSTextField.label(size: 12)
    private let icon = NSImageView()
    private var iconWidth: NSLayoutConstraint!

    var isStriped = false

    init() {
        super.init(frame: .zero)

        value.alignment = .right
        value.lineBreakMode = .byTruncatingMiddle
        value.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        iconWidth = icon.widthAnchor.constraint(equalToConstant: 0)

        addSubviews(label, icon, value)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            value.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            value.centerYAnchor.constraint(equalTo: centerYAnchor),
            icon.trailingAnchor.constraint(equalTo: value.leadingAnchor, constant: -5),
            icon.leadingAnchor.constraint(greaterThanOrEqualTo: label.trailingAnchor, constant: 16),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),
            icon.heightAnchor.constraint(equalToConstant: 16),
            iconWidth,
        ])
    }

    required init?(coder: NSCoder) { nil }

    func show(_ info: Info) {
        label.stringValue = info.label
        value.stringValue = info.value
        value.toolTip = info.value
        icon.image = info.icon
        iconWidth.constant = info.icon == nil ? 0 : 16
    }

    override func draw(_ dirtyRect: NSRect) {
        guard isStriped else { return }

        Style.faintFill.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 6, yRadius: 6).fill()
    }
}
