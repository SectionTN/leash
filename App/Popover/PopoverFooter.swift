import LeashCore
import SwiftUI

/// What the user can do about today: a top-up, a pause, the main window, and how bytes are being counted.
struct PopoverFooter: View {
    let digest: PlanDigest
    let control: FilterControl
    let actions: PopoverActions

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button("Add 200 MB") { Task { await control.addTopUp() } }
                PauseMenu(control: control) { Text("Pause…") }.fixedSize()
                Spacer()
                Button("Open Leash", action: actions.openMain).keyboardShortcut("o")
            }
            if digest.counting == .packets {
                Text("Counting every packet").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
