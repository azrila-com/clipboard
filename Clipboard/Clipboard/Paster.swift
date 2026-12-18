import AppBase
import AppKit
import Carbon.HIToolbox

struct Target {
    let app: NSRunningApplication
    let window: AXUIElement?

    var name: String { app.localizedName ?? "App" }

    static var frontmost: Target? {
        guard let app = NSWorkspace.shared.frontmostApplication, app != .current else { return nil }
        return Target(app: app, window: focusedWindow(of: app))
    }

    var isReady: Bool {
        guard !app.isTerminated, NSWorkspace.shared.frontmostApplication == app else { return false }
        guard let window else { return true }

        return Target.focusedWindow(of: app).map { CFEqual($0, window) } ?? false
    }

    private static func focusedWindow(of app: NSRunningApplication) -> AXUIElement? {
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, 0.1)

        var window: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXFocusedWindowAttribute as CFString, &window) == .success else { return nil }

        return (window as! AXUIElement)
    }
}

enum Format {
    case standard, rich, plain
    case only(String)
}

extension History {
    func objects(for entry: Entry, _ format: Format) async -> [NSPasteboardWriting]? {
        guard entry.files.isEmpty else {
            return entry.files.filter { FileManager.default.fileExists(atPath: $0) }.map { URL(filePath: $0) as NSURL }
        }

        let item = NSPasteboardItem()
        var hasText = entry.kind.isText

        let types: [String] = switch format {
        case .plain: []
        case .rich: entry.formats
        case .standard: hasText && Settings.prefersPlainText ? [] : entry.formats
        case .only(let type): [type]
        }

        if case .only = format { hasText = false }
        if hasText { item.setString(entry.text ?? "", forType: .string) }

        for type in types {
            guard let data = await blob(entry.id, type) else { continue }
            item.setData(data, forType: .init(type))
        }

        return item.types.isEmpty ? nil : [item]
    }
}

final class Paster {
    private let pasteboard: NSPasteboard
    private let monitor: Monitor

    init(pasteboard: NSPasteboard, monitor: Monitor) {
        self.pasteboard = pasteboard
        self.monitor = monitor
    }

    var changeCount: Int {
        monitor.settle()
        return pasteboard.changeCount
    }

    @discardableResult
    func write(_ objects: [NSPasteboardWriting], source: Source?) -> Bool {
        monitor.settle()

        let count = pasteboard.clearContents()
        pasteboard.writeObjects(objects)
        pasteboard.setString(source?.bundleID ?? "", forType: .init(Monitor.source))

        monitor.skip(pasteboard.changeCount)
        return pasteboard.changeCount == count
    }

    func paste(_ objects: [NSPasteboardWriting], source: Source?, into target: Target) async -> Bool {
        if NSWorkspace.shared.frontmostApplication != target.app {
            NSApp.yieldActivation(to: target.app)
            target.app.activate(from: .current, options: [])
        }

        guard await isReady(target), write(objects, source: source) else { return false }

        pressPaste()
        return true
    }

    private func isReady(_ target: Target) async -> Bool {
        for _ in 0..<60 {
            try? await Task.sleep(for: .milliseconds(10))
            if target.isReady { return true }
        }

        return false
    }

    private func pressPaste() {
        let source = CGEventSource(stateID: .combinedSessionState)
        source?.setLocalEventsFilterDuringSuppressionState(
            [.permitLocalMouseEvents, .permitSystemDefinedEvents],
            state: .eventSuppressionStateSuppressionInterval
        )

        let key = CGKeyCode(Keyboard.code(typing: "v") ?? kVK_ANSI_V)

        for isDown in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: isDown)
            event?.flags = .maskCommand
            event?.post(tap: .cgSessionEventTap)
        }
    }
}
