import AppBase
import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let storage = Storage { message in
        Task { @MainActor in Toast.show("Could not save. \(message)") }
    }
    private let monitor = Monitor(pasteboard: .general)
    private let permission = Permission()
    private lazy var shortcuts = Shortcuts(defaults: Settings.shortcuts)
    private lazy var recording = Recording(shortcuts) { Slot(rawValue: $0)?.title ?? $0 }
    private lazy var history = History(storage: storage)
    private lazy var paster = Paster(pasteboard: .general, monitor: monitor)
    private lazy var sequence = Sequence(history: history, paster: paster, permission: permission)
    private lazy var controller = PanelController(history: history, paster: paster, permission: permission)
    private lazy var statusItem = StatusItem(
        NSImage(systemSymbolName: "clipboard", accessibilityDescription: nil),
        settings: { [unowned self] in showSettings() },
        items: { [unowned self] in menuItems }
    )
    private lazy var settingsWindow = PaneWindow([
        Pane("General", "gearshape", provide(GeneralPane(history: history))),
        Pane("Pasting", "doc.on.clipboard", provide(PastingPane())),
        Pane("Privacy", "hand.raised", provide(PrivacyPane())),
    ])
    private var onboardingWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier!).count == 1 else {
            return NSApp.terminate(nil)
        }

        Settings.register()
        NSApp.mainMenu = .main { [unowned self] in showSettings() }
        showStatus()

        monitor.onDraft = { [unowned self] draft, source in record(draft, source) }
        history.onChange = { [unowned self] in controller.historyChanged() }
        controller.onOpen = { [unowned self] in monitor.check() }
        controller.onSettings = { [unowned self] in showSettings() }
        shortcuts.onTrigger = { [unowned self] id in Slot(rawValue: id).map(run) }

        observe()
        load()

        if !Settings.isOnboarded { showOnboarding() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        controller.show()
        return false
    }

    private var menuItems: [NSMenuItem] {
        let bindings = shortcuts.bindings

        return [
            .action(Slot.panel.title) { [unowned self] in controller.show() }.bound(to: bindings[Slot.panel.rawValue]),
            .action(Slot.sequence.title) { [unowned self] in run(.sequence) }.bound(to: bindings[Slot.sequence.rawValue]),
            .action(Slot.reset.title) { [unowned self] in run(.reset) }.bound(to: bindings[Slot.reset.rawValue]),
        ]
    }

    private func run(_ slot: Slot) {
        switch slot {
        case .panel:
            controller.toggle()
        case .sequence:
            controller.close()
            sequence.pasteNext()
        case .reset:
            sequence.reset()
        }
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
        statusItem.isDimmed = !Settings.isEnabled
    }

    private func showSettings() {
        controller.close()
        settingsWindow.show()
    }

    private func showOnboarding() {
        onboardingWindow = .welcome(provide(OnboardingView { [unowned self] isEnabled in
            UserDefaults.standard.set(true, forKey: Settings.Key.isOnboarded)
            UserDefaults.standard.set(isEnabled, forKey: Settings.Key.isEnabled)
            onboardingWindow?.close()
        }))

        NSApp.activate()
        onboardingWindow?.makeKeyAndOrderFront(nil)
    }

    private func provide(_ view: some View) -> AnyView {
        AnyView(
            view
                .environment(shortcuts)
                .environment(recording)
                .environment(permission)
        )
    }
}
