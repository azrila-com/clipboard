import AppBase
import SwiftUI

struct PastingPane: View {
    @AppStorage(Settings.Key.pastesByDefault) private var pastesByDefault = true
    @AppStorage(Settings.Key.prefersPlainText) private var prefersPlainText = false
    @AppStorage(Settings.Key.updatesHistory) private var updatesHistory = true
    @AppStorage(Settings.Key.sequenceTimeout) private var sequenceTimeout = 60.0

    var body: some View {
        PaneForm {
            Picker(selection: $pastesByDefault) {
                Text("Paste to Active App").tag(true)
                Text("Copy to Clipboard").tag(false)
            } label: {
                Text("Primary Action")
                Text("↩ does this action. ⌘↩ does the other one.")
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
    }
}
