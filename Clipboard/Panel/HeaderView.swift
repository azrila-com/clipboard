import AppBase
import AppKit

final class HeaderView: SearchHeader {
    private let filter = NSButton()
    private let back = NSButton()
    private let title = NSTextField.label(size: 15, weight: .medium)

    var onFilter: (() -> Void)?
    var onBack: (() -> Void)?

    var heading: String? {
        didSet { showHeading() }
    }

    init() {
        super.init("Type to filter entries…")

        search.setAccessibilityLabel("Filter entries")

        filter.bezelStyle = .accessoryBarAction
        filter.imagePosition = .imageTrailing
        filter.image = .symbol("chevron.down", size: 9, weight: .semibold)
        filter.font = .systemFont(ofSize: 12, weight: .medium)
        filter.target = self
        filter.action = #selector(pickFilter)
        filter.refusesFirstResponder = true
        filter.setContentHuggingPriority(.required, for: .horizontal)

        back.bezelStyle = .accessoryBarAction
        back.image = .symbol("chevron.left", size: 12, weight: .semibold)
        back.target = self
        back.action = #selector(goBack)
        back.refusesFirstResponder = true
        back.setAccessibilityLabel("Back")

        for view in [filter, back, title] { addArrangedSubview(view) }
        showHeading()
    }

    required init?(coder: NSCoder) { nil }

    var filterTitle: String {
        get { filter.title }
        set { filter.title = newValue }
    }

    private func showHeading() {
        title.stringValue = heading ?? ""

        for view in arrangedSubviews {
            let belongsToHeading = view === back || view === title
            view.isHidden = belongsToHeading ? heading == nil : heading != nil
        }
    }

    @objc private func pickFilter() {
        onFilter?()
    }

    @objc private func goBack() {
        onBack?()
    }
}
