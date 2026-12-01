import LeashCore
import SwiftUI

/// The extension doesn't answer: Try Again, Open Setup…, and the last numbers dimmed with their time. Polling keeps retrying.
struct UnreachableView: View {
    let control: FilterControl
    let actions: PopoverActions

    private var wording: Wording { .current }

    var body: some View {
        let time = control.snapshotTime.map(wording.time)
        PopoverFrame(
            title: control.lastDigest?.plan.name ?? "Leash", subtitle: time.map { "Last update \($0)" } ?? "",
            actions: actions
        ) {
            ContentUnavailableView {
                Label("Leash can't reach its extension", systemImage: "exclamationmark.triangle")
            } description: {
                Text(
                    (time.map { "The numbers below are from \($0). " } ?? "")
                        + "Blocking may still be on, using your last settings.")
            } actions: {
                Button("Try Again") { Task { await control.refresh() } }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                Button("Open Setup…", action: actions.openSetup)
            }
            if let time, let digest = control.lastDigest {
                VStack(alignment: .leading, spacing: 2) {
                    Text("At \(time)")
                    Text("\(digest.usedLine(wording))\(control.snapshotIsToday ? " today" : "")").monospacedDigit()
                }
                .foregroundStyle(.secondary)
                .opacity(0.7)
            }
            Text("This can happen after a macOS update, when the extension needs approval again.")
                .font(.caption)
                .foregroundStyle(.secondary)
        } leading: {
            EmptyView()
        }
    }
}
