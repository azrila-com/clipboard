import AppBase
import SwiftUI

struct GeneralPane: View {
    let history: History

    @AppStorage(Settings.Key.isEnabled) private var isEnabled = false
    @AppStorage(Settings.Key.retention) private var retention = Retention.week

    @State private var shorterRetention: Retention?

    var body: some View {
        PaneForm {
            Section {
                Toggle(isOn: $isEnabled) {
                    Text("Enable Clipboard History")
                    Text("Saves what you copy. When this is off, nothing new is saved and your entries stay.")
                }
                AccessRow("Clipboard needs it to paste into apps. Without it, the app copies and you press ⌘V.")
                LoginToggle()
                Picker(selection: retentionChoice) {
                    ForEach(Retention.allCases, id: \.self) { Text($0.title) }
                } label: {
                    Text("Keep history for")
                    Text("Older entries are deleted. Pinned entries stay.")
                }
            }

            Section("Shortcuts") {
                ForEach(Slot.allCases, id: \.self) { slot in
                    LabeledContent(slot.title) { Recorder(id: slot.rawValue) }
                }
            }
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
