import LeashCore
import SwiftUI

/// The window under the menu bar icon. It reports itself while open, so the numbers refresh every second.
struct PopoverView: View {
    let control: FilterControl
    let close: () -> Void
    let quit: () -> Void
    @State private var choosingFor: UUID?
    @State private var chosenApps: Set<AppKey> = []
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let movedTo = control.setAsideURL { SettingsUnreadableBanner(movedTo: movedTo) }
            if control.saveProblem != nil { SaveFailedBanner() }
            if let id = choosingFor, control.policy(for: id) == .block,
                let plan = control.configuration.plans.first(where: { $0.id == id })
            {
                ChooseAppsView(control: control, planID: id, planName: plan.name, chosen: $chosenApps) {
                    choosingFor = nil
                }
            } else {
                switch control.status {
                case .onPlan(let digest): OnPlanView(digest: digest, control: control, actions: actions)
                case .paused(let pause): PausedView(pause: pause, control: control, actions: actions)
                case .notPlan(let network):
                    NotPlanView(network: network, control: control, actions: actions) { id in
                        chosenApps = []
                        if control.policy(for: id) == .block { choosingFor = id }
                    }.id(network)
                case .loading: CheckingView(checking: false, actions: actions)
                case .checkingNetwork: CheckingView(checking: true, actions: actions)
                case .unreachable: UnreachableView(control: control, actions: actions)
                case .setupNeeded, .filterOff, .notConnected, .unidentified:
                    StatusMessageView(status: control.status, control: control, actions: actions)
                }
            }
        }
        .padding()
        .frame(width: typeSize.isAccessibilitySize ? 400 : 360, alignment: .leading)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { note in
            // A window opened from a menu shortcut comes in front, so the popover gets out of its way.
            if (note.object as? NSWindow)?.styleMask.contains(.titled) == true { close() }
        }
        .onAppear { control.surface(.popover, visible: true) }
        .onDisappear { control.surface(.popover, visible: false) }
    }

    private var actions: PopoverActions {
        PopoverActions(
            openMain: { thenClose { WindowPresenter.show(.main, using: openWindow) } },
            openApps: { filter in
                thenClose { WindowPresenter.show(.main, route: MainRoute(filter: filter), using: openWindow) }
            },
            openSetup: { thenClose { WindowPresenter.show(.setup, using: openWindow) } },
            openSettings: { thenClose { WindowPresenter.showSettings(using: openSettings) } },
            quit: { thenClose(quit) })
    }

    /// The action runs while the popover still holds the click, which macOS needs to bring Leash forward.
    private func thenClose(_ action: () -> Void) {
        action()
        close()
    }
}
