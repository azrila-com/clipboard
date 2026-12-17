import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let storage = Storage { message in
        Task { @MainActor in HUD.show("Could not save. \(message)") }
    }
    private let monitor = Monitor(pasteboard: .general)
    private let hotKeys = HotKeys()
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private lazy var history = History(storage: storage)
    private lazy var paster = Paster(pasteboard: .general, monitor: monitor)
    private lazy var sequence = Sequence(history: history, paster: paster)
    private lazy var controller = PanelController(history: history, paster: paster)
    private var settingsWindow: NSWindow?
    private var onboardingWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier!).count == 1 else {
            return NSApp.terminate(nil)
        }

        Settings.register()
        NSApp.mainMenu = mainMenu

        statusItem.button?.image = NSImage(systemSymbolName: "clipboard", accessibilityDescription: "Clipboard History")
        statusItem.menu = NSMenu()
        statusItem.menu?.delegate = self
        showStatus()

        monitor.onDraft = { [unowned self] draft, source in record(draft, source) }
        history.onChange = { [unowned self] in controller.historyChanged() }
        controller.onOpen = { [unowned self] in monitor.check() }
        controller.onSettings = { [unowned self] in showSettings() }

        hotKeys.on(.panel) { [unowned self] in controller.toggle() }
        hotKeys.on(.sequence) { [unowned self] in pasteNext() }
        hotKeys.on(.reset) { [unowned self] in sequence.reset() }

        observe()
        load()

        if !Settings.isOnboarded { showOnboarding() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        controller.show()
        return false
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let items: [(String, Selector, Slot?)] = [
            ("Open Clipboard History", #selector(openHistory), .panel),
            ("Paste Sequentially", #selector(pasteNext), .sequence),
            ("Reset Paste Sequence", #selector(resetSequence), .reset),
        ]

        for (title, action, slot) in items {
            let item = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
            guard let shortcut = slot.flatMap(Settings.shortcut), shortcut.key.count == 1 else { continue }

            item.keyEquivalent = shortcut.key
            item.keyEquivalentModifierMask = shortcut.flags
        }

        menu.addItem(.separator())
        menu.addItem(withTitle: "Settings…", action: #selector(showSettings), keyEquivalent: ",")
        menu.addItem(withTitle: "Quit Clipboard", action: #selector(NSApplication.terminate), keyEquivalent: "q")
    }

    private func load() {
        Task {
            do {
                try await history.load()
            } catch {
                controller.failure = "The history key in Keychain is not available. \(error.localizedDescription)"
                controller.historyChanged()
            }
        }
    }

    private func record(_ draft: Draft, _ source: Source?) {
        guard history.isReady else { return }

        let id = history.record(draft, source: source)

        guard draft.kind == .image, Settings.recognizesText, history[id]?.recognized == nil,
              let image = draft.formats.first.flatMap({ draft.blobs[$0] })
        else { return }

        Task {
            history.setRecognized(await Recognizer.text(in: image), for: id, revision: 0)
        }
    }

    private func observe() {
        let workspace = NSWorkspace.shared.notificationCenter

        on(NSWorkspace.didWakeNotification, in: workspace) { $0.history.expire() }
        on(NSWorkspace.sessionDidResignActiveNotification, in: workspace) { $0.controller.close() }
        on(Notification.Name("com.apple.screenIsLocked"), in: DistributedNotificationCenter.default()) { $0.controller.close() }
        on(UserDefaults.didChangeNotification, in: .default) { $0.showStatus() }

        let sweep = Timer(timeInterval: 3600, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.history.expire() }
        }
        RunLoop.main.add(sweep, forMode: .common)
    }

    private func on(_ name: Notification.Name, in center: NotificationCenter, _ action: @escaping @MainActor @Sendable (AppDelegate) -> Void) {
        center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                action(self)
            }
        }
    }

    private func showStatus() {
        statusItem.button?.appearsDisabled = !Settings.isEnabled
    }

    private var mainMenu: NSMenu {
        let menu = NSMenu()

        let app = NSMenu()
        app.addItem(withTitle: "Settings…", action: #selector(showSettings), keyEquivalent: ",")
        app.addItem(withTitle: "Quit Clipboard", action: #selector(NSApplication.terminate), keyEquivalent: "q")

        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll), keyEquivalent: "a")

        let window = NSMenu(title: "Window")
        window.addItem(withTitle: "Close", action: #selector(NSWindow.performClose), keyEquivalent: "w")

        for submenu in [app, edit, window] {
            let item = NSMenuItem()
            item.submenu = submenu
            menu.addItem(item)
        }

        return menu
    }

    @objc private func openHistory() {
        controller.show()
    }

    @objc private func pasteNext() {
        controller.close()
        sequence.pasteNext()
    }

    @objc private func resetSequence() {
        sequence.reset()
    }

    @objc private func showSettings() {
        controller.close()

        if settingsWindow == nil {
            settingsWindow = window(titled: "Clipboard Settings", SettingsView(history: history, hotKeys: hotKeys))
        }

        NSApp.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    private func showOnboarding() {
        onboardingWindow = window(titled: "Welcome", OnboardingView { [unowned self] isEnabled in
            UserDefaults.standard.set(true, forKey: Settings.Key.isOnboarded)
            UserDefaults.standard.set(isEnabled, forKey: Settings.Key.isEnabled)
            onboardingWindow?.close()
        })

        NSApp.activate()
        onboardingWindow?.makeKeyAndOrderFront(nil)
    }

    private func window(titled title: String, _ view: some View) -> NSWindow {
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.title = title
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.center()
        return window
    }
}
