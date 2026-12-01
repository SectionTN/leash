import LeashCore
import SwiftUI

/// The menu bar icon: one template glyph per status, and the label VoiceOver reads for it.
struct MenuBarLabel: View {
    let control: FilterControl
    @Environment(\.openWindow) private var openWindow
    @AppStorage(SetupView.postponedKey) private var postponed = false
    @State private var offeredSetup = false

    var body: some View {
        let status = control.status
        Image(status.glyph.rawValue)
            .accessibilityLabel(status.accessibilityLabel(locale: .autoupdatingCurrent))
            .onChange(of: status, initial: true) { _, status in offerSetup(status) }
    }

    /// Once per launch, the first known status opens setup if it isn't done and the user didn't choose Not Now.
    private func offerSetup(_ status: LeashStatus) {
        guard !offeredSetup, status != .loading else { return }
        offeredSetup = true
        if status == .setupNeeded, !postponed { WindowPresenter.show(.setup, using: openWindow) }
    }
}
