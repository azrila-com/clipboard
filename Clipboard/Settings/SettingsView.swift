import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    let history: History
    let hotKeys: HotKeys

    @AppStorage(Settings.Key.isEnabled) private var isEnabled = false
    @AppStorage(Settings.Key.retention) private var retention = Retention.week
    @AppStorage(Settings.Key.recognizesText) private var recognizesText = true
    @AppStorage(Settings.Key.savesRemoteItems) private var savesRemoteItems = false
    @AppStorage(Settings.Key.pastesByDefault) private var pastesByDefault = true
    @AppStorage(Settings.Key.prefersPlainText) private var prefersPlainText = false
    @AppStorage(Settings.Key.updatesHistory) private var updatesHistory = true
    @AppStorage(Settings.Key.sequenceTimeout) private var sequenceTimeout = 60.0
    @AppStorage(Settings.Key.disabledApps) private var disabledApps = ""

    @State private var launchesAtLogin = SMAppService.mainApp.status == .enabled
    @State private var canPaste = AXIsProcessTrusted()
    @State private var access = NSPasteboard.general.accessBehavior
    @State private var shorterRetention: Retention?

    var body: some View {
        Form {
            Section("General") {
                Toggle(isOn: $isEnabled) {
                    Text("Enable Clipboard History")
                    Text("Saves what you copy. When this is off, nothing new is saved and your entries stay.")
                }
                Toggle(isOn: $launchesAtLogin) {
                    Text("Launch at login")
                    Text("Starts the app when you log in to this Mac.")
                }
                Picker(selection: retentionChoice) {
                    ForEach(Retention.allCases, id: \.self) { Text($0.title) }
                } label: {
                    Text("Keep history for")
                    Text("Older entries are deleted. Pinned entries stay.")
                }
            }

            Section("Shortcuts") {
                ForEach(Slot.allCases, id: \.self) { ShortcutField(slot: $0, hotKeys: hotKeys) }
            }

            Section("Pasting") {
                Picker(selection: $pastesByDefault) {
                    Text("Paste to Active App").tag(true)
                    Text("Copy to Clipboard").tag(false)
                } label: {
                    Text("Primary Action")
                    Text("↵ does this action. ⌘↵ does the other one.")
                }
                Toggle(isOn: $prefersPlainText) {
                    Text("Prefer pasting as plain text")
                    Text("Removes fonts, colors and links when you paste text.")
                }
                Toggle(isOn: $updatesHistory) {
                    Text("Update history after action")
                    Text("Moves an entry to the top and counts it when you paste or copy it from history.")
                }
                Picker(selection: $sequenceTimeout) {
                    Text("30 Seconds").tag(30.0)
                    Text("1 Minute").tag(60.0)
                    Text("3 Minutes").tag(180.0)
                } label: {
                    Text("Sequence Timeout")
                    Text("Paste Sequentially starts again from the newest entry after this pause.")
                }
            }

            Section("Privacy") {
                Toggle(isOn: $recognizesText) {
                    Text("Text Recognition")
                    Text("Finds text in copied images on this Mac, so you can search for it.")
                }
                Toggle(isOn: $savesRemoteItems) {
                    Text("Save items copied on other devices")
                    Text("Saves Universal Clipboard items when they arrive. This downloads them from the other device.")
                }
                DisabledApps(apps: $disabledApps)
            }

            Section("Permissions") {
                LabeledContent {
                    if canPaste {
                        Text("Allowed")
                    } else {
                        Button("Allow…") { AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary) }
                    }
                } label: {
                    Text("Paste into apps")
                    Text("Needs Accessibility. Without it, the app copies and you press ⌘V.")
                }
                LabeledContent {
                    if access == .alwaysDeny || access == .ask {
                        Button("Open Privacy Settings…") {
                            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy")!)
                        }
                    } else {
                        Text("Allowed")
                    }
                } label: {
                    Text("Read the clipboard")
                    Text(access == .alwaysDeny ? "macOS blocks this app. New copies are not saved." : access == .ask ? "macOS asks each time. Set Paste from Other Apps to Allow." : "Needed to save what you copy.")
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 540, height: 680)
        .onChange(of: launchesAtLogin) { _, launches in
            try? launches ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
            launchesAtLogin = SMAppService.mainApp.status == .enabled
        }
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in
            canPaste = AXIsProcessTrusted()
            access = NSPasteboard.general.accessBehavior
        }
        .confirmationDialog(
            "Delete \(history.expiring(with: shorterRetention ?? retention).count) entries?",
            isPresented: Binding { shorterRetention != nil } set: { if !$0 { shorterRetention = nil } }
        ) {
            Button("Delete", role: .destructive) {
                retention = shorterRetention ?? retention
                history.expire()
            }
        } message: {
            Text("These entries are older than the new limit. Pinned entries stay.")
        }
    }

    private var retentionChoice: Binding<Retention> {
        Binding { retention } set: { choice in
            if history.expiring(with: choice).isEmpty {
                retention = choice
            } else {
                shorterRetention = choice
            }
        }
    }
}

private struct DisabledApps: View {
    @Binding var apps: String

    private var ids: [String] { apps.split(separator: "\n").map(String.init) }

    var body: some View {
        LabeledContent {
            Button("Add App…", action: add)
        } label: {
            Text("Disabled Applications")
            Text("Copies from these apps are not saved.")
        }

        ForEach(ids, id: \.self) { id in
            let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)

            LabeledContent {
                Button("Remove") { apps = ids.filter { $0 != id }.joined(separator: "\n") }
            } label: {
                Label {
                    Text(url?.deletingPathExtension().lastPathComponent ?? id)
                } icon: {
                    Image(nsImage: url.map { NSWorkspace.shared.icon(forFile: $0.path) } ?? NSImage(systemSymbolName: "app.dashed", accessibilityDescription: nil)!)
                        .resizable()
                        .frame(width: 20, height: 20)
                }
            }
        }
    }

    private func add() {
        let dialog = NSOpenPanel()
        dialog.directoryURL = URL(filePath: "/Applications")
        dialog.allowedContentTypes = [.application]
        dialog.allowsMultipleSelection = true

        guard dialog.runModal() == .OK else { return }

        let added = dialog.urls.compactMap { Bundle(url: $0)?.bundleIdentifier }.filter { !ids.contains($0) }
        apps = (ids + added).joined(separator: "\n")
    }
}

private struct ShortcutField: View {
    let slot: Slot
    let hotKeys: HotKeys

    @State private var shortcut: Shortcut?
    @State private var isRecording = false
    @State private var conflict: String?
    @State private var monitor: Any?

    var body: some View {
        LabeledContent {
            HStack(spacing: 6) {
                Button(isRecording ? "Type shortcut…" : shortcut?.symbols.joined() ?? "Record Shortcut") {
                    isRecording ? stop() : record()
                }
                .monospacedDigit()

                if shortcut != nil, !isRecording {
                    Button("Clear shortcut", systemImage: "xmark.circle.fill") { assign(nil) }
                        .buttonStyle(.borderless)
                        .labelStyle(.iconOnly)
                        .foregroundStyle(.secondary)
                }
            }
        } label: {
            Text(slot.title)
            if let conflict { Text(conflict).foregroundStyle(.red) }
        }
        .onAppear { shortcut = Settings.shortcut(slot) }
        .onDisappear(perform: stop)
    }

    private func record() {
        conflict = nil
        isRecording = true
        hotKeys.suspend()

        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if Keys(event) == Keys("esc") {
                stop()
            } else {
                assign(Shortcut(event))
            }
            return nil
        }
    }

    private func stop() {
        guard isRecording else { return }

        monitor.map(NSEvent.removeMonitor)
        monitor = nil
        isRecording = false
        hotKeys.resume()
    }

    private func assign(_ candidate: Shortcut?) {
        stop()
        conflict = hotKeys.assign(candidate, to: slot)
        shortcut = Settings.shortcut(slot)
    }
}
