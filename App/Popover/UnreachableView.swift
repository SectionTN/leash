import LeashCore
import SwiftUI

/// The extension doesn't answer: Try Again, Open Setup…, and the last numbers dimmed with their time. Polling keeps retrying.
struct UnreachableView: View {
    let control: FilterControl
    let actions: PopoverActions

    private var wording: Wording { .current }

    var body: some View {
        let time = control.snapshotTime.map(wording.time)
        // Only a plan has numbers to show below.
        let numbersTime = control.lastDigest == nil ? nil : time
        PopoverFrame(
            title: control.lastDigest?.plan.name ?? "Leash", subtitle: time.map { "Last update \($0)" } ?? "",
            actions: actions
        ) {
            ContentUnavailableView {
                Label("Leash can't reach its extension", systemImage: "exclamationmark.triangle")
            } description: {
                Text(
                    (numbersTime.map { "The numbers below are from \($0). " } ?? "")
                        + "Blocking may still be on, using your last settings.")
            } actions: {
                VStack(spacing: 8) {
                    Button("Try Again") { Task { await control.refresh() } }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                    HStack {
                        Button("Open Setup…", action: actions.openSetup)
                        // macOS holds every connection while the extension is stuck, and turning the filter off frees them.
                        Button("Turn Off Filter") { Task { await control.setEnabled(false) } }
                    }
                }
            }
            if let time = numbersTime, let digest = control.lastDigest {
                VStack(alignment: .leading, spacing: 2) {
                    Text("At \(time)")
                    Text("\(digest.usedLine(wording))\(control.snapshotIsToday ? " today" : "")").monospacedDigit()
                }
                .foregroundStyle(.secondary)
                .opacity(0.7)
            }
            Text(
                "If nothing loads, Turn Off Filter gets your Mac back online. "
                    + "This can happen after a macOS update, when the extension needs approval again."
            )
            .font(.caption)
            .foregroundStyle(.secondary)
        } leading: {
            EmptyView()
        }
    }
}
