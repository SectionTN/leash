import SwiftUI

/// The menu bar panel takes the keyboard only when a text field is clicked, so the popover claims it when it opens.
struct PopoverKeyFocus: NSViewRepresentable {
    let onEscape: () -> Void

    func makeNSView(context: Context) -> KeyOnShowView { KeyOnShowView() }

    func updateNSView(_ nsView: KeyOnShowView, context: Context) {
        nsView.onEscape = onEscape
    }
}
