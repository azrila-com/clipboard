import AppBase
import AppKit
import Carbon.HIToolbox

nonisolated enum Retention: String, CaseIterable, Sendable {
    case day, week, month, quarter, halfYear, year, unlimited

    var title: String {
        switch self {
        case .day: "1 Day"
        case .week: "1 Week"
        case .month: "1 Month"
        case .quarter: "3 Months"
        case .halfYear: "6 Months"
        case .year: "1 Year"
        case .unlimited: "Unlimited"
        }
    }

    func expiry(of date: Date) -> Date? {
        let calendar = Calendar.current

        return switch self {
        case .day: calendar.date(byAdding: .day, value: 1, to: date)
        case .week: calendar.date(byAdding: .day, value: 7, to: date)
        case .month: calendar.date(byAdding: .month, value: 1, to: date)
        case .quarter: calendar.date(byAdding: .month, value: 3, to: date)
        case .halfYear: calendar.date(byAdding: .month, value: 6, to: date)
        case .year: calendar.date(byAdding: .year, value: 1, to: date)
        case .unlimited: nil
        }
    }
}

nonisolated enum Slot: String, CaseIterable, Sendable {
    case panel, sequence, reset

    var title: String {
        switch self {
        case .panel: "Open Clipboard History"
        case .sequence: "Paste Sequentially"
        case .reset: "Reset Paste Sequence"
        }
    }
}

nonisolated enum Settings {
    enum Key {
        static let isOnboarded = "isOnboarded"
        static let isEnabled = "isEnabled"
        static let retention = "retention"
        static let recognizesText = "recognizesText"
        static let savesRemoteItems = "savesRemoteItems"
        static let disabledApps = "disabledApps"
        static let pastesByDefault = "pastesByDefault"
        static let prefersPlainText = "prefersPlainText"
        static let updatesHistory = "updatesHistory"
        static let sequenceTimeout = "sequenceTimeout"
        static let filter = "filter"
    }

    private static var store: UserDefaults { .standard }

    static func register() {
        store.register(defaults: [
            Key.retention: Retention.week.rawValue,
            Key.recognizesText: true,
            Key.disabledApps: "com.apple.Passwords\ncom.apple.keychainaccess",
            Key.pastesByDefault: true,
            Key.updatesHistory: true,
            Key.sequenceTimeout: 60,
        ])
    }

    static var isOnboarded: Bool { store.bool(forKey: Key.isOnboarded) }
    static var isEnabled: Bool { store.bool(forKey: Key.isEnabled) }
    static var retention: Retention { Retention(rawValue: store.string(forKey: Key.retention) ?? "") ?? .week }
    static var recognizesText: Bool { store.bool(forKey: Key.recognizesText) }
    static var savesRemoteItems: Bool { store.bool(forKey: Key.savesRemoteItems) }
    static var disabledApps: [String] { store.string(forKey: Key.disabledApps)?.components(separatedBy: "\n") ?? [] }
    static var pastesByDefault: Bool { store.bool(forKey: Key.pastesByDefault) }
    static var prefersPlainText: Bool { store.bool(forKey: Key.prefersPlainText) }
    static var updatesHistory: Bool { store.bool(forKey: Key.updatesHistory) }
    static var sequenceTimeout: TimeInterval { store.double(forKey: Key.sequenceTimeout) }

    static var filter: Filter {
        get { Filter(rawValue: store.integer(forKey: Key.filter)) }
        set { store.set(newValue.rawValue, forKey: Key.filter) }
    }
}

nonisolated extension Settings {
    private struct SavedShortcut: Decodable {
        let keyCode: Int
        let modifiers: UInt
    }

    static var shortcuts: [String: Hotkey] {
        var shortcuts = [Slot.panel.rawValue: Hotkey(kVK_ANSI_V, [.control, .shift])]

        for slot in Slot.allCases {
            guard let data = store.data(forKey: "shortcut.\(slot.rawValue)") else { continue }

            let saved = try? JSONDecoder().decode(SavedShortcut.self, from: data)
            shortcuts[slot.rawValue] = saved.map { Hotkey($0.keyCode, NSEvent.ModifierFlags(rawValue: $0.modifiers)) }
        }

        return shortcuts
    }
}
