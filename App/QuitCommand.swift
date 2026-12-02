import SwiftUI

/// The app menu's Quit item. It asks inside the key press, so the quit question gets the keyboard even from the popover.
struct QuitCommand: View {
    let quit: () -> Void

    var body: some View {
        Button("Quit Leash", action: quit)
            .keyboardShortcut("q")
    }
}
