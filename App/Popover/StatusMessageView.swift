import LeashCore
import SwiftUI

/// The states with one message and one fix: the filter is off, no connection, or a network Leash can't identify.
struct StatusMessageView: View {
    let status: LeashStatus
    let control: FilterControl
    let actions: PopoverActions

    var body: some View {
        PopoverFrame(actions: actions) {
            switch status {
            case .filterOff:
                StatusCard(
                    title: "Leash is off", message: "Leash isn't counting or blocking on any network.",
                    control: control, actions: actions
                ) {
                    Button {
                        Task { await control.setEnabled(true) }
                    } label: {
                        PillTitle(title: "Turn On Leash", height: 30)
                    }
                    .inkPill()
                    .keyboardShortcut(.defaultAction)
                }
                Text("macOS may ask you to allow Leash again.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(.top, 11)
                    .padding(.horizontal, PopoverView.inset)
            case .notConnected:
                StatusCard(
                    title: "You're not connected", message: "Join your hotspot or Wi‑Fi, and Leash checks it.",
                    control: control, actions: actions)
            default:
                StatusCard(
                    title: "Leash can't identify this network", message: "Wait a moment or reconnect.",
                    control: control, actions: actions
                ) {
                    Button {
                        Task { await control.refresh() }
                    } label: {
                        PillTitle(title: "Try Again", height: 30)
                    }
                    .inkPill()
                }
            }
        }
    }
}
