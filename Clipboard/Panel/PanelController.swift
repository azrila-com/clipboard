import AppKit

final class PanelController: NSObject, NSWindowDelegate, NSTextFieldDelegate {
    enum Pick {
        case newest, top, kept
    }

    let history: History
    let paster: Paster
    let panel = Panel()
    let header = HeaderView()
    let footer = FooterView()
    let menu = CommandMenu()
    let editor = EditorView()
    let browser = NSView()
    let list: EntryList
    private let preview: PreviewView
    private let divider = Hairline(.vertical)
    private let notice = NSTextField.label(size: 15, weight: .medium, color: .secondaryLabelColor)
    private let hint = NSTextField.label(size: 12, color: .tertiaryLabelColor)

    var target: Target?
    var filter = Settings.filter
    var failure: String?
    var isHolding = false
    var isBusy = false
    var isDiscarding = false
    var isPristine = true
    var isBlocked = false
    var editing: UUID?
    var renaming: UUID?

    var onOpen: (() -> Void)?
    var onSettings: (() -> Void)?

    init(history: History, paster: Paster) {
        self.history = history
        self.paster = paster
        list = EntryList(history: history)
        preview = PreviewView(history: history)
        super.init()

        build()

        panel.delegate = self
        header.search.delegate = self
        header.onFilter = { [unowned self] in openFilters() }
        header.onBack = { [unowned self] in leaveEditor() }
        list.onSelect = { [unowned self] in
            isPristine = false
            selectionChanged()
        }
        list.onActivate = { [unowned self] in runPrimary() }
        list.onMenu = { [unowned self] in openActions() }
        footer.primary.onClick = { [unowned self] in editor.isOpen ? saveEdit() : runPrimary() }
        footer.actions.onClick = { [unowned self] in openActions() }
        menu.onClose = { [unowned self] in header.focus() }
        editor.onChange = { [unowned self] in
            isDiscarding = false
            updateFooter()
        }
        panel.onPreviewEnd = { [unowned self] in
            isHolding = false
            panel.makeKeyAndOrderFront(nil)
        }

        NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { [unowned self] event in
            event.window === panel && handle(event) ? nil : event
        }
    }

    var selected: Entry? {
        list.selected.flatMap { history[$0] }
    }

    func toggle() {
        panel.isVisible ? close() : show()
    }

    func show() {
        onOpen?()

        target = .frontmost
        isBlocked = NSPasteboard.general.accessBehavior == .alwaysDeny
        isPristine = true
        list.showsNumbers = false
        header.search.stringValue = ""
        menu.close()
        leaveEditor()
        cancelRename()

        panel.place()
        reload(.newest)

        panel.makeKeyAndOrderFront(nil)
        header.focus()
    }

    func close() {
        guard panel.isVisible else { return }

        panel.orderOut(nil)
        list.showsNumbers = false

        guard NSApp.isActive, let app = target?.app else { return }

        NSApp.yieldActivation(to: app)
        app.activate(from: .current, options: [])
    }

    func historyChanged() {
        guard panel.isVisible else { return }
        reload(isPristine ? .newest : .kept)
    }

    func reload(_ pick: Pick) {
        let query = header.search.stringValue
        let found = history.search(query, filter: filter)
        let id: UUID? = switch pick {
        case .newest:
            found.recent.first ?? found.pinned.first
        case .top:
            found.pinned.first ?? found.recent.first
        case .kept:
            [list.selected, list.selected.flatMap(list.neighbor)].compactMap(\.self)
                .first(where: Set(found.pinned + found.recent).contains) ?? found.pinned.first ?? found.recent.first
        }

        let pinned = found.pinned.isEmpty ? [] : [Row.section("Pinned")] + found.pinned.map(Row.entry)
        list.show(pinned + sections(of: found.recent), query: query, selecting: id)
        header.filterTitle = filter.title

        showNotice(hasResults: id != nil)
        selectionChanged()
    }

    func selectionChanged() {
        preview.show(selected, query: header.search.stringValue)
        updateFooter()
    }

    func updateFooter() {
        footer.caption = isBlocked ? "macOS blocks clipboard access. New copies are not saved." : "Clipboard History"

        if editor.isOpen {
            footer.primary.show("Save", Keys("↵", .command))
            footer.primary.isHidden = false
            footer.primary.isEnabled = !editor.text.isEmpty
            footer.actions.isHidden = true
            return
        }

        footer.primary.show(pastesFirst ? "Paste to \(target?.name ?? "App")" : "Copy to Clipboard", Keys("↵"))
        footer.primary.isEnabled = true
        footer.primary.isHidden = selected == nil
        footer.actions.isHidden = selected == nil
    }

    func windowDidResignKey(_ notification: Notification) {
        guard !isHolding else { return }
        close()
    }

    func controlTextDidChange(_ notification: Notification) {
        isPristine = false
        refresh()
    }

    func refresh() {
        reload(header.search.stringValue.isEmpty ? .newest : .top)
    }

    private func build() {
        guard let root = panel.contentView else { return }

        notice.alignment = .center
        hint.alignment = .center

        root.addSubviews(header, browser, editor, menu, footer)
        browser.addSubviews(list, divider, preview, notice, hint)

        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: root.topAnchor),
            header.heightAnchor.constraint(equalToConstant: Style.headerHeight),
            footer.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            footer.heightAnchor.constraint(equalToConstant: Style.footerHeight),

            list.topAnchor.constraint(equalTo: browser.topAnchor),
            list.bottomAnchor.constraint(equalTo: browser.bottomAnchor),
            list.leadingAnchor.constraint(equalTo: browser.leadingAnchor),
            list.widthAnchor.constraint(equalTo: browser.widthAnchor, multiplier: Style.listShare),

            divider.topAnchor.constraint(equalTo: browser.topAnchor),
            divider.bottomAnchor.constraint(equalTo: browser.bottomAnchor),
            divider.leadingAnchor.constraint(equalTo: list.trailingAnchor),

            preview.topAnchor.constraint(equalTo: browser.topAnchor),
            preview.bottomAnchor.constraint(equalTo: browser.bottomAnchor),
            preview.leadingAnchor.constraint(equalTo: divider.trailingAnchor),
            preview.trailingAnchor.constraint(equalTo: browser.trailingAnchor),

            notice.centerXAnchor.constraint(equalTo: browser.centerXAnchor),
            notice.centerYAnchor.constraint(equalTo: browser.centerYAnchor, constant: -10),
            hint.centerXAnchor.constraint(equalTo: browser.centerXAnchor),
            hint.topAnchor.constraint(equalTo: notice.bottomAnchor, constant: 6),
            hint.widthAnchor.constraint(lessThanOrEqualTo: browser.widthAnchor, constant: -48),
        ])

        for bar in [header, footer] as [NSView] {
            bar.leadingAnchor.constraint(equalTo: root.leadingAnchor).isActive = true
            bar.trailingAnchor.constraint(equalTo: root.trailingAnchor).isActive = true
        }

        for layer in [browser, editor, menu] as [NSView] {
            NSLayoutConstraint.activate([
                layer.topAnchor.constraint(equalTo: header.bottomAnchor),
                layer.bottomAnchor.constraint(equalTo: footer.topAnchor),
                layer.leadingAnchor.constraint(equalTo: root.leadingAnchor),
                layer.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            ])
        }
    }

    private func sections(of ids: [UUID]) -> [Row] {
        let calendar = Calendar.current
        var rows: [Row] = []
        var day = Date.distantFuture

        for id in ids {
            guard let date = history.lastCopied(id) else { continue }

            if date < day {
                day = calendar.startOfDay(for: date)
                rows.append(.section(title(of: day, calendar)))
            }

            rows.append(.entry(id))
        }

        return rows
    }

    private func title(of day: Date, _ calendar: Calendar) -> String {
        if calendar.isDateInToday(day) { return "Today" }
        if calendar.isDateInYesterday(day) { return "Yesterday" }

        let isThisYear = calendar.isDate(day, equalTo: .now, toGranularity: .year)
        return day.formatted(isThisYear ? .dateTime.weekday(.wide).day().month(.wide) : .dateTime.day().month(.wide).year())
    }

    private func showNotice(hasResults: Bool) {
        let isEmpty = history.count == 0

        notice.isHidden = hasResults || !history.isReady && failure == nil
        hint.isHidden = notice.isHidden
        divider.isHidden = !hasResults

        if let failure {
            notice.stringValue = "History is locked"
            hint.stringValue = failure
        } else if isEmpty {
            notice.stringValue = "No entries yet"
            hint.stringValue = Settings.isEnabled ? "Copy something. It appears here." : "Clipboard history is off. Turn it on in Settings (⌘,)."
        } else {
            notice.stringValue = "No Results"
            hint.stringValue = ""
        }
    }
}
