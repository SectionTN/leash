import LeashCore
import SwiftUI

/// Pausing lives in the extension's configuration, so a timed pause ends on time even while Leash is quit.
struct PauseMenu<Label: View>: View {
    let control: FilterControl
    @ViewBuilder let label: () -> Label

    var body: some View {
        Menu {
            Button("For 15 Minutes") { pause(minutes: 15) }
            Button("For 1 Hour") { pause(minutes: 60) }
            Button("Until I Turn It On") { pause(minutes: nil) }
            Divider()
            Button("Count Only, Don't Block") { Task { await control.pause(Pause(mode: .countOnly)) } }
        } label: {
            label()
        }
    }

    /// From a timed pause, the minutes are added to its end, so Pause Longer never shortens it.
    private func pause(minutes: Double?) {
        let now = Date()
        let next = Pause.full(minutes: minutes, after: control.configuration.activePause(at: now), now: now)
        Task { await control.pause(next) }
    }
}
