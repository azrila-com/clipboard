import AppBase
import AppKit

final class EditorView: NSView, NSTextViewDelegate {
    private let scroll = NSTextView.scrollableTextView()
    private let placeholder = NSTextField.label("Add content…", size: 13, color: .placeholderTextColor)
    private var original = ""

    var onChange: (() -> Void)?

    private var editor: NSTextView { scroll.documentView as! NSTextView }

    var isOpen: Bool { !isHidden }
    var text: String { editor.string }
    var isDirty: Bool { text != original }

    init() {
        super.init(frame: .zero)
        isHidden = true

        editor.delegate = self
        editor.isRichText = false
        editor.allowsUndo = true
        editor.drawsBackground = false
        editor.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        editor.textContainerInset = NSSize(width: Style.padding, height: 16)
        editor.textContainer?.lineFragmentPadding = 0
        editor.isAutomaticQuoteSubstitutionEnabled = false
        editor.isAutomaticDashSubstitutionEnabled = false
        editor.isAutomaticTextReplacementEnabled = false
        editor.isAutomaticSpellingCorrectionEnabled = false
        editor.setAccessibilityLabel("Content")
        scroll.drawsBackground = false

        pin(scroll)
        addSubviews(placeholder)
        NSLayoutConstraint.activate([
            placeholder.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Style.padding),
            placeholder.topAnchor.constraint(equalTo: topAnchor, constant: 16),
        ])
    }

    required init?(coder: NSCoder) { nil }

    func open(_ text: String) {
        original = text
        editor.string = text
        editor.undoManager?.removeAllActions()
        placeholder.isHidden = !text.isEmpty
        isHidden = false

        window?.makeFirstResponder(editor)
        editor.setSelectedRange(NSRange(location: (text as NSString).length, length: 0))
    }

    func close() {
        isHidden = true
    }

    func textDidChange(_ notification: Notification) {
        placeholder.isHidden = !text.isEmpty
        onChange?()
    }
}
