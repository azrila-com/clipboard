import AppKit
import Carbon.HIToolbox

nonisolated enum Slot: Int, CaseIterable, Sendable {
    case panel, sequence, reset

    var title: String {
        switch self {
        case .panel: "Open Clipboard History"
        case .sequence: "Paste Sequentially"
        case .reset: "Reset Paste Sequence"
        }
    }

    var key: String { "shortcut.\(self)" }
}

nonisolated struct Shortcut: Codable, Equatable, Sendable {
    var keyCode: UInt32
    var modifiers: UInt
    var key: String

    static let panel = Shortcut(keyCode: UInt32(kVK_ANSI_V), modifiers: NSEvent.ModifierFlags([.control, .shift]).rawValue, key: "v")

    var flags: NSEvent.ModifierFlags { NSEvent.ModifierFlags(rawValue: modifiers) }

    var carbonModifiers: UInt32 {
        let pairs: [(NSEvent.ModifierFlags, Int)] = [(.command, cmdKey), (.option, optionKey), (.control, controlKey), (.shift, shiftKey)]
        return UInt32(pairs.filter { flags.contains($0.0) }.reduce(0) { $0 | $1.1 })
    }

    var isReservedBySystem: Bool {
        var copied: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&copied) == noErr, let keys = copied?.takeRetainedValue() as? [[String: Any]] else { return false }

        return keys.contains {
            $0[kHISymbolicHotKeyEnabled as String] as? Bool == true
                && $0[kHISymbolicHotKeyCode as String] as? UInt32 == keyCode
                && $0[kHISymbolicHotKeyModifiers as String] as? UInt32 == carbonModifiers
        }
    }
}

extension Shortcut {
    init(_ event: NSEvent) {
        self.init(keyCode: UInt32(event.keyCode), modifiers: event.modifierFlags.intersection(Keys.modifiers).rawValue, key: event.key)
    }

    var symbols: [String] { Keys(key, flags).symbols }
}

final class HotKeys {
    private var references: [Slot: EventHotKeyRef] = [:]
    private var actions: [Slot: () -> Void] = [:]

    init() {
        var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))

        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            var id = EventHotKeyID()
            GetEventParameter(
                event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                nil, MemoryLayout<EventHotKeyID>.size, nil, &id
            )

            guard let context, let slot = Slot(rawValue: Int(id.id)) else { return noErr }
            let center = Unmanaged<HotKeys>.fromOpaque(context).takeUnretainedValue()

            MainActor.assumeIsolated { center.actions[slot]?() }
            return noErr
        }, 1, &pressed, Unmanaged.passUnretained(self).toOpaque(), nil)
    }

    func on(_ slot: Slot, action: @escaping () -> Void) {
        actions[slot] = action
        register(Settings.shortcut(slot), for: slot)
    }

    func assign(_ shortcut: Shortcut?, to slot: Slot) -> String? {
        if let shortcut {
            guard !shortcut.flags.isDisjoint(with: [.command, .control, .option]) else { return "Use ⌘, ⌃ or ⌥ in the shortcut." }
            guard !Slot.allCases.contains(where: { $0 != slot && Settings.shortcut($0) == shortcut }) else { return "Another command uses this shortcut." }
            guard !shortcut.isReservedBySystem else { return "macOS uses this shortcut." }
        }

        guard register(shortcut, for: slot) else {
            register(Settings.shortcut(slot), for: slot)
            return "Another app uses this shortcut."
        }

        Settings.setShortcut(shortcut, for: slot)
        return nil
    }

    func suspend() {
        for slot in Slot.allCases { register(nil, for: slot) }
    }

    func resume() {
        for slot in Slot.allCases { register(Settings.shortcut(slot), for: slot) }
    }

    @discardableResult
    private func register(_ shortcut: Shortcut?, for slot: Slot) -> Bool {
        if let old = references.removeValue(forKey: slot) { UnregisterEventHotKey(old) }
        guard let shortcut else { return true }

        var reference: EventHotKeyRef?
        let id = EventHotKeyID(signature: OSType(0x434C_4950), id: UInt32(slot.rawValue))
        let status = RegisterEventHotKey(shortcut.keyCode, shortcut.carbonModifiers, id, GetApplicationEventTarget(), 0, &reference)

        guard status == noErr, let reference else { return false }

        references[slot] = reference
        return true
    }
}
