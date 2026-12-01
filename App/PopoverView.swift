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
        Group {
            switch control.status {
            case .onPlan(let digest): OnPlanView(digest: digest, control: control, actions: actions)
            default: other
            }
        }
        .padding()
        .frame(width: typeSize.isAccessibilitySize ? 400 : 360, alignment: .leading)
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

    private var other: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(control.status.accessibilityLabel(locale: .autoupdatingCurrent))
                .font(.headline)
            Divider()
            if control.status == .setupNeeded || control.status == .filterOff {
                Button("Continue Setup", action: actions.openSetup)
            }
            Button("Open Leash", action: actions.openMain).keyboardShortcut("o")
            Button("Settings…", action: actions.openSettings).keyboardShortcut(",")
            Button("Quit Leash", action: actions.quit).keyboardShortcut("q")
        }
    }

    /// Closing through dismiss ends the menu bar session, so the next click on the icon opens the popover again.
    private func closeThen(_ action: () -> Void) {
        dismiss()
        action()
    }
}
