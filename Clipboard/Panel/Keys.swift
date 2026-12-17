import AppKit

struct Keys: Equatable {
    static let modifiers: NSEvent.ModifierFlags = [.command, .option, .control, .shift]

    var key: String
    var flags: NSEvent.ModifierFlags

    init(_ key: String, _ flags: NSEvent.ModifierFlags = []) {
        self.key = key
        self.flags = flags
    }

    init(_ event: NSEvent) {
        key = event.key
        flags = event.modifierFlags.intersection(Keys.modifiers)
    }

    var symbols: [String] {
        let marks: [(NSEvent.ModifierFlags, String)] = [(.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")]
        return marks.filter { flags.contains($0.0) }.map(\.1) + [key.uppercased()]
    }
}

extension NSEvent {
    private static let named: [UInt16: String] = [
        36: "↵", 76: "↵", 53: "esc", 126: "↑", 125: "↓", 123: "←", 124: "→", 48: "⇥", 51: "⌫", 49: "space",
        18: "1", 19: "2", 20: "3", 21: "4", 23: "5", 22: "6", 26: "7", 28: "8", 25: "9", 29: "0",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12",
    ]
    private static let ansi: [UInt16: String] = [
        0: "a", 1: "s", 7: "x", 8: "c", 9: "v", 12: "q", 13: "w", 14: "e", 16: "y", 31: "o", 35: "p", 40: "k", 43: ",", 47: ".",
    ]

    var key: String {
        if let name = NSEvent.named[keyCode] { return name }

        let typed = charactersIgnoringModifiers?.lowercased() ?? ""
        return !typed.isEmpty && typed.allSatisfy(\.isASCII) ? typed : NSEvent.ansi[keyCode] ?? typed
    }
}

final class KeysView: NSView {
    private static let font = NSFont.systemFont(ofSize: 11, weight: .medium)
    private static let height: CGFloat = 18
    private static let spacing: CGFloat = 2

    var symbols: [String] = [] {
        didSet {
            invalidateIntrinsicContentSize()
            needsDisplay = true
        }
    }

    convenience init(_ keys: Keys?) {
        self.init(frame: .zero)
        symbols = keys?.symbols ?? []
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
    }

    override var intrinsicContentSize: NSSize {
        let width = widths.reduce(0, +) + KeysView.spacing * CGFloat(max(symbols.count - 1, 0))
        return NSSize(width: width, height: KeysView.height)
    }

    override func draw(_ dirtyRect: NSRect) {
        let attributes: [NSAttributedString.Key: Any] = [.font: KeysView.font, .foregroundColor: Style.keyText]
        var x: CGFloat = 0

        for (symbol, width) in zip(symbols, widths) {
            let cap = NSRect(x: x, y: (bounds.height - KeysView.height) / 2, width: width, height: KeysView.height)
            Style.keyFill.setFill()
            NSBezierPath(roundedRect: cap, xRadius: 4.5, yRadius: 4.5).fill()

            let size = (symbol as NSString).size(withAttributes: attributes)
            (symbol as NSString).draw(
                at: NSPoint(x: cap.midX - size.width / 2, y: cap.midY - size.height / 2),
                withAttributes: attributes
            )

            x += width + KeysView.spacing
        }
    }

    private var widths: [CGFloat] {
        symbols.map { max(KeysView.height, ceil(($0 as NSString).size(withAttributes: [.font: KeysView.font]).width) + 9) }
    }
}
