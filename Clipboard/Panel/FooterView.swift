import AppBase
import AppKit

final class FooterView: ActionFooter {
    private let field = NSTextField.input("Entry name")

    var isRenaming: Bool { !field.isHidden }

    init() {
        super.init(icon: .symbol("clipboard", size: 13, weight: .medium))

        caption = "Clipboard History"
        field.isHidden = true
        field.setAccessibilityLabel("Entry name")
        leading.addArrangedSubview(field)
    }

    required init?(coder: NSCoder) { nil }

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
