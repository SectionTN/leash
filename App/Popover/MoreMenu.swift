import SwiftUI

/// The header's More button. Its shortcuts also work while the popover is open, through the footer and the app menu.
struct MoreMenu: View {
    let actions: PopoverActions

    var body: some View {
        Menu {
            Button("Open Leash", action: actions.openMain).keyboardShortcut("o")
            Button("Settings…", action: actions.openSettings).keyboardShortcut(",")
            Divider()
            Button("Quit Leash", action: actions.quit).keyboardShortcut("q")
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("More")
    }
}
