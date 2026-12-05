import LeashCore
import SwiftUI

/// A full pause: when it ends, Resume Now, and the day's figures from before it.
struct PausedView: View {
    let pause: Pause
    let control: FilterControl
    let actions: PopoverActions

    private var wording: Wording { .current }

    var body: some View {
        let digest = control.lastDigest
        PopoverFrame(
            title: digest?.plan.name ?? "Leash",
            subtitle: digest.map { "Data plan · \($0.network.interfaceType.displayName) · paused" } ?? "Paused",
            actions: actions
        ) {
            ContentUnavailableView {
                Label(wording.pauseTitle(pause), systemImage: "pause.circle")
            } description: {
                Text("Leash isn't counting or blocking. Your carrier still is.")
            } actions: {
                Button("Resume Now") { Task { await control.pause(nil) } }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
            if let digest {
                Text("Before the pause: \(digest.usedLine(wording))\(control.snapshotIsToday ? " today" : "").")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        } leading: {
            if pause.until != nil { PauseMenu(control: control) { Text("Pause Longer…") }.fixedSize() }
        }
    }
}
