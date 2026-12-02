import LeashCore
import SwiftUI

/// The window under the menu bar icon. It reports itself while open, so the numbers refresh every second.
struct PopoverView: View {
    let control: FilterControl
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let movedTo = control.setAsideURL { SettingsUnreadableBanner(movedTo: movedTo) }
            switch control.status {
            case .onPlan(let digest): OnPlanView(digest: digest, control: control, actions: actions)
            case .paused(let pause): PausedView(pause: pause, control: control, actions: actions)
            case .notPlan(let network): NotPlanView(network: network, control: control, actions: actions)
            case .loading: CheckingView(checking: false, actions: actions)
            case .checkingNetwork: CheckingView(checking: true, actions: actions)
            case .unreachable: UnreachableView(control: control, actions: actions)
            case .setupNeeded, .filterOff, .notConnected, .unidentified:
                StatusMessageView(status: control.status, control: control, actions: actions)
            }
        }
        .padding()
        .frame(width: typeSize.isAccessibilitySize ? 400 : 360, alignment: .leading)
        .background(PopoverKeyFocus { dismiss() })
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { note in
            // A window opened from a menu shortcut comes in front, so the popover gets out of its way.
            if (note.object as? NSWindow)?.styleMask.contains(.titled) == true { dismiss() }
        }
        .onAppear { control.surface(.popover, visible: true) }
        .onDisappear { control.surface(.popover, visible: false) }
    }

    private var actions: PopoverActions {
        PopoverActions(
            openMain: { closeThen { WindowPresenter.show(.main, using: openWindow) } },
            openSetup: { closeThen { WindowPresenter.show(.setup, using: openWindow) } },
            openSettings: { closeThen { WindowPresenter.showSettings(using: openSettings) } },
            quit: { closeThen { WindowPresenter.quit() } })
    }

    /// Closing through dismiss ends the menu bar session, so the next click on the icon opens the popover again.
    private func closeThen(_ action: () -> Void) {
        dismiss()
        action()
    }
}
