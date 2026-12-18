import AppBase
import SwiftUI

struct OnboardingView: View {
    let onChoice: (Bool) -> Void

    var body: some View {
        WelcomeForm("Keeps what you copy, so you can paste it again.") {
            Section {
                fact("doc.on.doc", "What is saved", "Text, links, colors, images, and references to copied files.")
                fact("lock", "Where", "Only on this Mac, encrypted. The app never uses the network.")
                fact("clock", "How long", "\(Settings.retention.title). Pinned entries stay. You can change this in Settings.")
                fact("eye.slash", "What is skipped", "Passwords, Keychain Access, and anything an app marks as private. You can add more apps in Settings.")
            }

            Section {
                AccessRow("Optional. Without it, the app copies and you press ⌘V.")

                LabeledContent {
                    Recorder(id: Slot.panel.rawValue)
                } label: {
                    Text(Slot.panel.title)
                    Text("Press it in any app, or use the menu bar icon.")
                }

                LoginToggle()
            }
        } buttons: {
            Button("Not Now") { onChoice(false) }
            Button("Enable Clipboard History") { onChoice(true) }
                .keyboardShortcut(.defaultAction)
        }
    }

    private func fact(_ symbol: String, _ title: String, _ text: String) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).fontWeight(.medium)
                Text(text).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        } icon: {
            Image(systemName: symbol).foregroundStyle(.secondary).frame(width: 22)
        }
    }
}
