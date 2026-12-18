import AppBase
import SwiftUI
import UniformTypeIdentifiers

struct PrivacyPane: View {
    @AppStorage(Settings.Key.recognizesText) private var recognizesText = true
    @AppStorage(Settings.Key.savesRemoteItems) private var savesRemoteItems = false
    @AppStorage(Settings.Key.disabledApps) private var disabledApps = ""

    @State private var access = NSPasteboard.general.accessBehavior

    var body: some View {
        PaneForm(height: 520) {
            Section {
                Toggle(isOn: $recognizesText) {
                    Text("Text Recognition")
                    Text("Finds text in copied images on this Mac, so you can search for it.")
                }
                Toggle(isOn: $savesRemoteItems) {
                    Text("Save items copied on other devices")
                    Text("Saves Universal Clipboard items when they arrive. This downloads them from the other device.")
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

            Section {
                DisabledApps(apps: $disabledApps)
            }
        }
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in
            access = NSPasteboard.general.accessBehavior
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
