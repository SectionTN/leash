import LeashCore
import SwiftUI

/// The window under the menu bar icon. It reports itself while open, so the numbers refresh every second.
struct PopoverView: View {
    let control: FilterControl
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(control.status.accessibilityLabel(locale: .autoupdatingCurrent))
                .font(.headline)
            Divider()
            if control.status == .setupNeeded || control.status == .filterOff {
                Button("Continue Setup") { closeThen { WindowPresenter.show(.setup, using: openWindow) } }
            }
            Button("Open Leash") { closeThen { WindowPresenter.show(.main, using: openWindow) } }
                .keyboardShortcut("o")
            Button("Settings…") { closeThen { WindowPresenter.showSettings(using: openSettings) } }
                .keyboardShortcut(",")
            Button("Quit Leash") { closeThen { WindowPresenter.quit() } }
                .keyboardShortcut("q")
        }
        .padding()
        .frame(width: 360, alignment: .leading)
        .onAppear { control.surface(.popover, visible: true) }
        .onDisappear { control.surface(.popover, visible: false) }
    }

    /// Closing through dismiss ends the menu bar session, so the next click on the icon opens the popover again.
    private func closeThen(_ action: () -> Void) {
        dismiss()
        action()
    }
}
