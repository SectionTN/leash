import SwiftUI

/// The card's More button. Its shortcuts also work while the popover is open, through the footer and the app menu.
struct MoreMenu: View {
    let actions: PopoverActions

    var body: some View {
        Menu {
            Button("Open Leash", action: actions.openMain).keyboardShortcut("o")
            Button("Settings…", action: actions.openSettings).keyboardShortcut(",")
            #if DIRECT
                CheckForUpdatesButton()
            #endif
            Divider()
            Button("Quit Leash", action: actions.quit).keyboardShortcut("q")
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.system(size: 15, weight: .medium))
                .frame(width: 28, height: 28)
                .onCard(in: .circle)
        }
        .labelMenu()
        .accessibilityLabel("More")
    }
}
