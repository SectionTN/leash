import LeashCore
import SwiftUI

/// The status item hosts this view so requests that arrive at launch can open SwiftUI windows.
struct WindowOpener: View {
    let control: FilterControl
    let showPopover: () -> Void
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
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
                    case .notificationSettings:
                        WindowRequests.shared.settingsTab = .notifications
                        WindowPresenter.showSettings(using: openSettings)
                    }
                }
            }
    }

    /// The first known status opens setup if it isn't done and the user didn't choose Not Now.
    private func offerSetup(_ status: LeashStatus) {
        #if DEBUG
            // Two of the sample states of setup never get past loading.
            let isKnown = status != .loading || Demo.setup != nil
        #else
            let isKnown = status != .loading
        #endif
        guard !offeredSetup, isKnown else { return }
        offeredSetup = true
        #if DEBUG
            if let screen = Demo.screen {
                switch screen {
                case .setup: WindowPresenter.show(.setup, using: openWindow)
                case .notifications: WindowRequests.shared.pending.append(.notificationSettings)
                case .settings: WindowPresenter.showSettings(using: openSettings)
                case .appearance:
                    WindowRequests.shared.settingsTab = .appearance
                    WindowPresenter.showSettings(using: openSettings)
                case .plans, .history, .hours, .off: WindowPresenter.show(.main, using: openWindow)
                case .edit, .other, .add:
                    let plan = screen == .other ? control.configuration.plans.last?.id : control.currentPlanID
                    let route = MainRoute(
                        plan: plan, editing: screen == .edit, adding: screen == .add ? control.snapshot?.network : nil)
                    WindowPresenter.show(.main, route: route, using: openWindow)
                }
                return
            }
        #endif
        if status == .setupNeeded, !postponed { WindowPresenter.show(.setup, using: openWindow) }
    }
}
