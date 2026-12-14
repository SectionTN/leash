import LeashCore
import SwiftUI

/// What the user can do about today: a top-up, a pause and the main window.
struct PopoverFooter: View {
    let control: FilterControl
    let actions: PopoverActions

    var body: some View {
        HStack {
            Button(AddDataAmount.title) { Task { await control.addTopUp() } }
                .accessibilityLabel(AddDataAmount.accessibilityTitle)
            PauseMenu(control: control) { Text("Pause…") }.fixedSize()
            Spacer()
            Button("Open Leash", action: actions.openMain).keyboardShortcut("o")
        }
    }
}
