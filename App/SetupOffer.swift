import LeashCore
import SwiftUI

/// Opens setup once per launch when it isn't done. It lives hidden in the status item, since only a SwiftUI view can open windows.
struct SetupOffer: View {
    let control: FilterControl
    @Environment(\.openWindow) private var openWindow
    @AppStorage(SetupView.postponedKey) private var postponed = false
    @State private var offeredSetup = false

    var body: some View {
        Color.clear
            .frame(width: 1, height: 1)
            .accessibilityHidden(true)
            .onChange(of: control.status, initial: true) { _, status in offerSetup(status) }
    }

    /// The first known status opens setup if it isn't done and the user didn't choose Not Now.
    private func offerSetup(_ status: LeashStatus) {
        guard !offeredSetup, status != .loading else { return }
        offeredSetup = true
        if status == .setupNeeded, !postponed { WindowPresenter.show(.setup, using: openWindow) }
    }
}
