import SwiftUI

/// The app menu's Settings item, which brings the window in front even when Command-comma comes from the popover.
struct SettingsCommand: View {
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Button("Settings…") { WindowPresenter.showSettings(using: openSettings) }
            .keyboardShortcut(",")
    }
}
