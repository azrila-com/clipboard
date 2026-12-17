import SwiftUI

struct OnboardingView: View {
    let onChoice: (Bool) -> Void

    @State private var canPaste = AXIsProcessTrusted()

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: "clipboard")
                    .font(.system(size: 30, weight: .light))
                    .foregroundStyle(.tint)
                    .padding(.bottom, 6)
                Text("Clipboard History")
                    .font(.title2.weight(.semibold))
                Text("Keeps what you copy, so you can paste it again.")
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 14) {
                fact("doc.on.doc", "What is saved", "Text, links, colors, images, and references to copied files.")
                fact("lock", "Where", "Only on this Mac, encrypted. The app never uses the network.")
                fact("clock", "How long", "\(Settings.retention.title). Pinned entries stay. You can change this in Settings.")
                fact("eye.slash", "What is skipped", "Passwords, Keychain Access, and anything an app marks as private. You can add more apps in Settings.")
                fact("keyboard", "How to open", "Press \(Settings.shortcut(.panel)?.symbols.joined() ?? "your shortcut") in any app, or use the menu bar icon.")
            }

            HStack {
                if !canPaste {
                    Button("Allow Pasting into Apps…") {
                        AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
                    }
                    .help("Optional. Needs Accessibility. Without it, the app copies and you press ⌘V.")
                }
                Spacer()
                Button("Not Now") { onChoice(false) }
                Button("Enable Clipboard History") { onChoice(true) }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(28)
        .frame(width: 520)
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in
            canPaste = AXIsProcessTrusted()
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
