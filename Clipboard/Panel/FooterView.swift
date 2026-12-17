import AppKit

final class HintButton: NSView {
    private let label = NSTextField.label(size: 12, weight: .medium)
    private let keys = KeysView(nil)
    private var isHovered = false { didSet { needsDisplay = true } }

    var onClick: (() -> Void)?
    var isEnabled = true { didSet { alphaValue = isEnabled ? 1 : 0.4 } }

    init() {
        super.init(frame: .zero)

        addSubviews(label, keys)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            keys.leadingAnchor.constraint(equalTo: label.trailingAnchor, constant: 7),
            keys.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            keys.centerYAnchor.constraint(equalTo: centerYAnchor),
            heightAnchor.constraint(equalToConstant: 28),
        ])

        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
    }

    required init?(coder: NSCoder) { nil }

    func show(_ title: String, _ shortcut: Keys) {
        label.stringValue = title
        keys.symbols = shortcut.symbols
        setAccessibilityLabel(title)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard isHovered, isEnabled else { return }

        Style.fill.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 7, yRadius: 7).fill()
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
    }

    override func mouseUp(with event: NSEvent) {
        guard isEnabled, bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
        onClick?()
    }

    override func accessibilityPerformPress() -> Bool {
        onClick?()
        return true
    }
}

final class FooterView: NSView, NSTextFieldDelegate {
    private let icon = NSImageView(image: .symbol("clipboard", size: 13, weight: .medium)!)
    private let title = NSTextField.label(size: 12, weight: .medium, color: .secondaryLabelColor)
    private let field = NSTextField()
    private let divider = Hairline(.vertical)
    private let line = Hairline(.horizontal)
    private var restore: DispatchWorkItem?

    let primary = HintButton()
    let actions = HintButton()

    var caption = "Clipboard History" {
        didSet {
            guard restore == nil else { return }
            title.stringValue = caption
        }
    }

    var isRenaming: Bool { !field.isHidden }

    init() {
        super.init(frame: .zero)

        icon.contentTintColor = .secondaryLabelColor
        title.stringValue = caption
        title.wantsLayer = true
        actions.show("Actions", Keys("k", .command))

        field.isHidden = true
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 13)
        field.placeholderString = "Entry name"
        field.cell?.isScrollable = true
        field.cell?.usesSingleLineMode = true
        field.setAccessibilityLabel("Entry name")

        let buttons = NSStackView(views: [primary, divider, actions])
        buttons.spacing = 4
        divider.heightAnchor.constraint(equalToConstant: 14).isActive = true

        addSubviews(icon, title, field, buttons, line)
        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),
            title.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 8),
            title.centerYAnchor.constraint(equalTo: centerYAnchor),
            title.trailingAnchor.constraint(lessThanOrEqualTo: buttons.leadingAnchor, constant: -12),
            field.leadingAnchor.constraint(equalTo: title.leadingAnchor),
            field.centerYAnchor.constraint(equalTo: centerYAnchor),
            field.trailingAnchor.constraint(equalTo: buttons.leadingAnchor, constant: -12),
            buttons.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            buttons.centerYAnchor.constraint(equalTo: centerYAnchor),
            line.leadingAnchor.constraint(equalTo: leadingAnchor),
            line.trailingAnchor.constraint(equalTo: trailingAnchor),
            line.topAnchor.constraint(equalTo: topAnchor),
        ])
    }

    required init?(coder: NSCoder) { nil }

    func flash(_ message: String) {
        restore?.cancel()

        let transition = CATransition()
        transition.type = .fade
        transition.duration = 0.15
        title.layer?.add(transition, forKey: nil)
        title.stringValue = message
        title.textColor = .labelColor
        NSAccessibility.post(element: title, notification: .announcementRequested, userInfo: [.announcement: message])

        let restore = DispatchWorkItem { [weak self] in
            guard let self else { return }

            self.restore = nil
            title.layer?.add(transition, forKey: nil)
            title.stringValue = caption
            title.textColor = .secondaryLabelColor
        }
        self.restore = restore
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2, execute: restore)
    }

    func beginRename(_ name: String) {
        title.isHidden = true
        field.isHidden = false
        field.stringValue = name
        window?.makeFirstResponder(field)
    }

    func endRename() -> String {
        field.isHidden = true
        title.isHidden = false
        return field.stringValue
    }
}
