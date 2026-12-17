import AppKit

final class HeaderView: NSView {
    let search = NSTextField()
    private let filter = NSButton()
    private let back = NSButton()
    private let title = NSTextField.label(size: 15, weight: .medium)
    private let line = Hairline(.horizontal)

    var onFilter: (() -> Void)?
    var onBack: (() -> Void)?

    var heading: String? {
        didSet {
            title.stringValue = heading ?? ""
            title.isHidden = heading == nil
            back.isHidden = heading == nil
            search.isHidden = heading != nil
            filter.isHidden = heading != nil
        }
    }

    init() {
        super.init(frame: .zero)

        search.isBordered = false
        search.drawsBackground = false
        search.focusRingType = .none
        search.font = .systemFont(ofSize: 16)
        search.placeholderString = "Type to filter entries…"
        search.cell?.isScrollable = true
        search.cell?.usesSingleLineMode = true
        search.setAccessibilityLabel("Filter entries")

        filter.bezelStyle = .accessoryBarAction
        filter.imagePosition = .imageTrailing
        filter.image = .symbol("chevron.down", size: 9, weight: .semibold)
        filter.font = .systemFont(ofSize: 12, weight: .medium)
        filter.target = self
        filter.action = #selector(pickFilter)
        filter.refusesFirstResponder = true

        back.bezelStyle = .accessoryBarAction
        back.image = .symbol("chevron.left", size: 12, weight: .semibold)
        back.target = self
        back.action = #selector(goBack)
        back.refusesFirstResponder = true
        back.setAccessibilityLabel("Back")

        addSubviews(search, filter, back, title, line)
        NSLayoutConstraint.activate([
            search.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 20),
            search.centerYAnchor.constraint(equalTo: centerYAnchor),
            search.trailingAnchor.constraint(equalTo: filter.leadingAnchor, constant: -12),
            filter.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            filter.centerYAnchor.constraint(equalTo: centerYAnchor),
            back.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            back.centerYAnchor.constraint(equalTo: centerYAnchor),
            title.leadingAnchor.constraint(equalTo: back.trailingAnchor, constant: 8),
            title.centerYAnchor.constraint(equalTo: centerYAnchor),
            line.leadingAnchor.constraint(equalTo: leadingAnchor),
            line.trailingAnchor.constraint(equalTo: trailingAnchor),
            line.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])

        filter.setContentHuggingPriority(.required, for: .horizontal)
        back.isHidden = true
        title.isHidden = true
    }

    required init?(coder: NSCoder) { nil }

    var filterTitle: String {
        get { filter.title }
        set { filter.title = newValue }
    }

    func focus() {
        window?.makeFirstResponder(search)
        search.currentEditor()?.selectedRange = NSRange(location: search.stringValue.utf16.count, length: 0)
    }

    @objc private func pickFilter() {
        onFilter?()
    }

    @objc private func goBack() {
        onBack?()
    }
}
