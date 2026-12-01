import LeashCore
import SwiftUI

/// Pausing lives in the extension's configuration, so a timed pause ends on time even while Leash is quit.
struct PauseMenu<Label: View>: View {
    let control: FilterControl
    @ViewBuilder let label: () -> Label

    var body: some View {
        Menu {
            Button("For 15 Minutes") { pause(.full, minutes: 15) }
            Button("For 1 Hour") { pause(.full, minutes: 60) }
            Button("Until I Turn It On") { pause(.full, minutes: nil) }
            Divider()
            Button("Count Only, Don't Block") { pause(.countOnly, minutes: nil) }
        } label: {
            label()
        }
    }

    private func pause(_ mode: Pause.Mode, minutes: Double?) {
        let until = minutes.map { Date().addingTimeInterval($0 * 60) }
        Task { await control.pause(Pause(mode: mode, until: until)) }
    }
}
