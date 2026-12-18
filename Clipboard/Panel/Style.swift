import AppBase
import AppKit

extension Style {
    static let padding: CGFloat = 24
    static let listShare: CGFloat = 0.38

    static var faintFill: NSColor { .labelColor.withAlphaComponent(0.045) }
    static var highlight: NSColor { .controlAccentColor.withAlphaComponent(0.28) }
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
