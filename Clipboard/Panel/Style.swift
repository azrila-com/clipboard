import AppKit

enum Style {
    static let headerHeight: CGFloat = 60
    static let footerHeight: CGFloat = 40
    static let rowHeight: CGFloat = 38
    static let sectionHeight: CGFloat = 28
    static let inset: CGFloat = 8
    static let padding: CGFloat = 24
    static let listShare: CGFloat = 0.38

    static var fill: NSColor { .labelColor.withAlphaComponent(0.09) }
    static var faintFill: NSColor { .labelColor.withAlphaComponent(0.045) }
    static var highlight: NSColor { .controlAccentColor.withAlphaComponent(0.28) }
    static var keyFill: NSColor { .labelColor.withAlphaComponent(0.12) }
    static var keyText: NSColor { .labelColor.withAlphaComponent(0.7) }
}

extension NSTextField {
    static func label(_ text: String = "", size: CGFloat = 13, weight: NSFont.Weight = .regular, color: NSColor = .labelColor) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: size, weight: weight)
        label.textColor = color
        label.lineBreakMode = .byTruncatingTail
        return label
    }
}

extension NSImage {
    private static var symbols: [String: NSImage] = [:]

    static func symbol(_ name: String, size: CGFloat = 14, weight: NSFont.Weight = .regular) -> NSImage? {
        let key = "\(name) \(size) \(weight.rawValue)"
        if let cached = symbols[key] { return cached }

        let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: size, weight: weight))
        symbols[key] = image
        return image
    }
}

extension NSView {
    func addSubviews(_ views: NSView...) {
        for view in views {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
    }

    func fill(_ parent: NSView, insets: NSEdgeInsets = NSEdgeInsets()) {
        translatesAutoresizingMaskIntoConstraints = false
        parent.addSubview(self)

        NSLayoutConstraint.activate([
            leadingAnchor.constraint(equalTo: parent.leadingAnchor, constant: insets.left),
            trailingAnchor.constraint(equalTo: parent.trailingAnchor, constant: -insets.right),
            topAnchor.constraint(equalTo: parent.topAnchor, constant: insets.top),
            bottomAnchor.constraint(equalTo: parent.bottomAnchor, constant: -insets.bottom),
        ])
    }

}

final class Hairline: NSView {
    enum Axis {
        case horizontal, vertical
    }

    convenience init(_ axis: Axis) {
        self.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        (axis == .horizontal ? heightAnchor : widthAnchor).constraint(equalToConstant: 1).isActive = true
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.separatorColor.setFill()
        bounds.fill(using: .sourceOver)
    }
}

extension String {
    func highlighted(_ query: String, font: NSFont, lineSpacing: CGFloat = 0) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = lineSpacing
        paragraph.lineBreakMode = lineSpacing > 0 ? .byWordWrapping : .byTruncatingTail

        let styled = NSMutableAttributedString(string: self, attributes: [
            .font: font,
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: paragraph,
        ])

        for range in ranges(matching: query) {
            styled.addAttribute(.backgroundColor, value: Style.highlight, range: range)
        }

        return styled
    }

    func ranges(matching query: String) -> [NSRange] {
        guard !query.isEmpty else { return [] }

        let text = self as NSString
        var ranges: [NSRange] = []
        var rest = NSRange(location: 0, length: text.length)

        while ranges.count < 500 {
            let found = text.range(of: query, options: [.caseInsensitive, .diacriticInsensitive], range: rest)
            guard found.length > 0 else { break }

            ranges.append(found)
            rest = NSRange(location: found.upperBound, length: text.length - found.upperBound)
        }

        return ranges
    }
}
