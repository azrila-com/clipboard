import AppBase
import AppKit

final class PanelController: NSObject, NSWindowDelegate, NSTextFieldDelegate {
    enum Pick {
        case newest, top, kept
    }

    let history: History
    let paster: Paster
    let permission: Permission
    let header = HeaderView()
    let footer = FooterView()
    let panel: Panel
    let editor = EditorView()
    let browser = NSView()
    let list: EntryList
    private let preview: PreviewView
    private let divider = Hairline(.vertical)
    private let notice = NoticeView()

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

    init(history: History, paster: Paster, permission: Permission) {
        self.history = history
        self.paster = paster
        self.permission = permission
        panel = Panel(header: header, footer: footer)
        list = EntryList(history: history)
        preview = PreviewView(history: history)
        super.init()

        build()

        panel.delegate = self
        panel.onKey = { [unowned self] keys in handle(keys) }
        panel.onFlags = { [unowned self] flags in
            list.showsNumbers = flags == .command && !menu.isOpen && !editor.isOpen && !footer.isRenaming
        }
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
        editor.onChange = { [unowned self] in
            isDiscarding = false
            updateFooter()
        }
        panel.onPreviewEnd = { [unowned self] in
            isHolding = false
            panel.makeKeyAndOrderFront(nil)
        }

        panel.place()
        panel.warmUp()
    }

    var menu: ActionMenu { panel.actionMenu }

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

        let pinned = found.pinned.isEmpty ? [] : [.section("Pinned")] + found.pinned.map(ListRow.item)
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
            footer.primary.show("Save", Keys("↩", .command))
            footer.primary.isHidden = false
            footer.primary.isEnabled = !editor.text.isEmpty
            footer.showsActions = false
            return
        }

        footer.primary.show(pastesFirst ? "Paste to \(target?.name ?? "App")" : "Copy to Clipboard", Keys("↩"))
        footer.primary.isEnabled = true
        footer.primary.isHidden = selected == nil
        footer.showsActions = selected != nil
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
        panel.body.pin(browser)
        panel.body.pin(editor)
        browser.addSubviews(list, divider, preview, notice)

        NSLayoutConstraint.activate([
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
            notice.centerYAnchor.constraint(equalTo: browser.centerYAnchor),
            notice.widthAnchor.constraint(lessThanOrEqualTo: browser.widthAnchor, constant: -48),
        ])
    }

    private func sections(of ids: [UUID]) -> [ListRow<UUID>] {
        let calendar = Calendar.current
        var rows: [ListRow<UUID>] = []
        var day = Date.distantFuture

        for id in ids {
            guard let date = history.lastCopied(id) else { continue }

            if date < day {
                day = calendar.startOfDay(for: date)
                rows.append(.section(title(of: day, calendar)))
            }

            rows.append(.item(id))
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
        notice.isHidden = hasResults || !history.isReady && failure == nil
        divider.isHidden = !hasResults

        if let failure {
            notice.show("History is locked", failure)
        } else if history.count == 0 {
            notice.show("No entries yet", Settings.isEnabled ? "Copy something. It appears here." : "Clipboard history is off. Turn it on in Settings (⌘,).")
        } else {
            notice.show("No Results")
        }
    }
}
