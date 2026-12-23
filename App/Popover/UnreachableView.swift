import LeashCore
import SwiftUI

/// The extension doesn't answer: Try Again, Turn Off Leash, and the last numbers with their time. Polling keeps retrying.
struct UnreachableView: View {
    let control: FilterControl
    let actions: PopoverActions

    private var wording: Wording { .current }

    var body: some View {
        PopoverFrame(actions: actions) {
            StatusCard(
                title: "Leash stopped responding", message: "Blocking may still be on, using your last settings.",
                control: control, actions: actions
            ) {
                let retry: SetupCheck.Action = control.setup.isActive == true ? .retryConnection : .retryExtensionCheck
                Button {
                    Task { await control.retryConnection() }
                } label: {
                    PillTitle(title: retry.title, height: 30)
                }
                .accessibilityLabel(retry.accessibilityLabel)
                .inkPill()
                .keyboardShortcut(.defaultAction)
                // macOS holds every connection while the extension is stuck, and turning the filter off frees them.
                Button {
                    Task { await control.setEnabled(false) }
                } label: {
                    PillTitle(title: "Turn Off Leash", height: 30)
                }
                .lightPill()
            }
            VStack(alignment: .leading, spacing: 0) {
                Text("If websites stop loading, Turn Off Leash gets your Mac back online.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                // Only a plan has numbers to show.
                if let time = control.snapshotTime, let digest = control.lastDigest {
                    Divider().padding(.top, 16)
                    lastNumbers(digest, at: time).padding(.top, 11)
                }
            }
            .padding(.top, 11)
            .padding(.horizontal, PopoverView.inset)
        } leading: {
            Button("Open Setup...", action: actions.openSetup)
        }
    }

    private func lastNumbers(_ digest: PlanDigest, at time: Date) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text("At \(wording.time(time))").foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Text("\(digest.usedLine(wording))\(control.snapshotIsToday ? " today" : "")")
        }
        .monospacedDigit()
        .accessibilityElement(children: .combine)
    }
}
