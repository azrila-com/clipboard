import AppBase
import AppKit

extension PanelController {
    func handle(_ keys: Keys) -> Bool {
        if menu.isOpen {
            guard keys != Keys("p", .command) else {
                menu.close()
                return true
            }
            return menu.handle(keys)
        }

        if editor.isOpen { return handleEditor(keys) }
        if footer.isRenaming { return handleRename(keys) }
        return handleList(keys)
    }

    private func handleList(_ keys: Keys) -> Bool {
        switch keys {
        case Keys("↓"): move(by: 1)
        case Keys("↑"): move(by: -1)
        case Keys("↩"): runPrimary()
        case Keys("⎋"): escape()
        case Keys("k", .command): openActions()
        case Keys("p", .command): openFilters()
        case Keys(",", .command): onSettings?()
        case Keys("w", .command), Keys("q", .command): close()
        default:
            if keys.flags == .command, let number = Int(keys.key) {
                runPrimary(at: (number + 9) % 10)
                return true
            }

            guard keys.flags.isDisjoint(with: [.command, .control, .option]) else {
                guard let entry = selected, let action = actions(for: entry).joined().first(where: { $0.keys == keys }) else { return false }

                run(action)
                return true
            }

            if panel.firstResponder !== header.search.currentEditor() { header.focus() }
            return false
        }

        return true
    }

    private func handleEditor(_ keys: Keys) -> Bool {
        switch keys {
        case Keys("↩", .command): saveEdit()
        case Keys("⎋"): cancelEdit()
        default: return false
        }

        return true
    }

    private func handleRename(_ keys: Keys) -> Bool {
        switch keys {
        case Keys("↩"): commitRename()
        case Keys("⎋"): cancelRename()
        default: return false
        }

        return true
    }

    private func move(by step: Int) {
        isPristine = false
        list.move(by: step)
    }

    private func escape() {
        guard !header.search.stringValue.isEmpty else { return close() }

        header.search.stringValue = ""
        reload(.newest)
    }

    private func run(_ action: Action) {
        if let page = action.page {
            menu.open(page(), anchor: .bottom)
        } else {
            action.run()
        }
    }
}
