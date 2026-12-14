import LeashCore
import SwiftUI

/// The states with one message and one fix: setup not finished, filter off, not connected, network not identified.
struct StatusMessageView: View {
    let status: LeashStatus
    let control: FilterControl
    let actions: PopoverActions

    var body: some View {
        switch status {
        case .setupNeeded:
            PopoverFrame(title: "Leash", subtitle: "Setup needed", actions: actions) {
                setup
            } leading: {
                EmptyView()
            }
        case .filterOff:
            PopoverFrame(title: "Leash", subtitle: "Off", actions: actions) {
                ContentUnavailableView {
                    Label {
                        Text("Leash is off")
                    } icon: {
                        GlyphIcon(glyph: .off)
                    }
                } description: {
                    Text(
                        "Leash isn't counting or blocking on any network."
                    )
                } actions: {
                    Button("Turn On Leash") { Task { await control.setEnabled(true) } }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                }
                Text("macOS may ask you to allow Leash again.").font(.caption).foregroundStyle(.secondary)
            } leading: {
                EmptyView()
            }
        case .notConnected:
            PopoverFrame(title: "Leash", subtitle: "Not connected", actions: actions) {
                ContentUnavailableView(
                    "You're not connected", systemImage: "wifi.slash",
                    description: Text("Join your hotspot or Wi‑Fi, and Leash checks it."))
            } leading: {
                EmptyView()
            }
        default:
            PopoverFrame(title: "Leash", subtitle: "Network not identified", actions: actions) {
                ContentUnavailableView {
                    Label("Leash can't identify this network", systemImage: "questionmark.circle")
                } description: {
                    Text("Leash can't tell which network this is yet. Wait a moment or reconnect.")
                } actions: {
                    Button("Try Again") { Task { await control.refresh() } }
                }
            } leading: {
                EmptyView()
            }
        }
    }

    /// The three setup steps with their state, and the way back into the setup window.
    private var setup: some View {
        let done = [
            control.setup.phase == .active, control.filterCheck.health == .ok, !control.configuration.plans.isEmpty,
        ]
        let steps = ["Turn on Leash in System Settings", "Allow Leash to filter network content", "Add your data plan"]
        return VStack(alignment: .leading, spacing: 10) {
            Text("Finish setting up Leash").font(.headline)
            Text("Nothing is counted or blocked yet.").foregroundStyle(.secondary)
            ForEach(steps.indices, id: \.self) { index in
                Label {
                    Text(steps[index])
                } icon: {
                    Image(systemName: done[index] ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(done[index] ? .green : .secondary)
                }
                .accessibilityValue(done[index] ? "Done" : "Not done")
            }
            HStack {
                Spacer()
                let continuing = done.contains(true) || control.setup.isStarted
                Button(continuing ? "Continue Setup" : "Set Up Leash", action: actions.openSetup)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
        }
    }
}
