import LeashCore
import SwiftUI

/// The status item hosts this view so requests that arrive at launch can open SwiftUI windows.
struct WindowOpener: View {
    let control: FilterControl
    let showPopover: () -> Void
    @Environment(\.openWindow) private var openWindow
    @AppStorage(SetupView.postponedKey) private var postponed = false
    @State private var offeredSetup = false

    var body: some View {
        Color.clear
            .frame(width: 1, height: 1)
            .accessibilityHidden(true)
            .onChange(of: control.status, initial: true) { _, status in offerSetup(status) }
            .onChange(of: WindowRequests.shared.pending, initial: true) { _, requests in
                guard !requests.isEmpty else { return }
                WindowRequests.shared.pending.removeFirst(requests.count)
                for request in requests {
                    switch request {
                    case .main(let route): WindowPresenter.show(.main, route: route, using: openWindow)
                    case .popover: showPopover()
                    }
                }
            }
    }

    /// The first known status opens setup if it isn't done and the user didn't choose Not Now.
    private func offerSetup(_ status: LeashStatus) {
        guard !offeredSetup, status != .loading else { return }
        offeredSetup = true
        if status == .setupNeeded, !postponed { WindowPresenter.show(.setup, using: openWindow) }
    }
}
