import SwiftUI

/// A popover opened inside the menu bar popover takes the keyboard only when its text field is clicked, so it claims it.
struct PopoverKeyFocus: NSViewRepresentable {
    let onEscape: () -> Void

    func makeNSView(context: Context) -> KeyOnShowView { KeyOnShowView() }

    func updateNSView(_ nsView: KeyOnShowView, context: Context) {
        nsView.onEscape = onEscape
    }
}
