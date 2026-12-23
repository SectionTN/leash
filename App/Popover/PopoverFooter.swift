import LeashCore
import SwiftUI

/// What the user can do about today: a top-up, a pause and the main window.
struct PopoverFooter: View {
    let control: FilterControl
    let actions: PopoverActions
    var offersTopUp = true
    var offersPause = true

    var body: some View {
        HStack(spacing: 6) {
            if offersTopUp {
                Button(AddDataAmount.title) { Task { await control.addTopUp() } }
                    .accessibilityLabel(AddDataAmount.accessibilityTitle)
            }
            if offersPause { PauseMenu(control: control) { Text("Pause…") }.fixedSize() }
            Spacer()
            Button("Open Leash", action: actions.openMain).keyboardShortcut("o")
        }
        .lightPill()
    }
}
