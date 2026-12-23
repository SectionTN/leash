import LeashCore
import SwiftUI

/// Why Leash isn't counting as usual, with the one way out. The same status the popover and the menu bar icon show.
struct StateNotice {
    let symbol: String
    let tint: Color
    let title: String
    let text: String
    let button: String
    let action: () -> Void
}

extension StateNotice {
    /// Nil while Leash counts, or has nothing to count.
    @MainActor init?(control: FilterControl, openSetup: @escaping () -> Void) {
        switch control.status {
        case .unreachable:
            self.init(
                symbol: "exclamationmark.triangle", tint: .orange, title: "Leash stopped responding",
                text: "These are your saved rules. Today's use is missing until Leash responds again.",
                button: "Open Setup…", action: openSetup)
        case .filterOff:
            self.init(
                symbol: "power", tint: .secondary, title: "Leash is off",
                text: "Leash isn't counting or blocking on any network.", button: "Turn On Leash"
            ) {
                Task { await control.setEnabled(true) }
            }
        case .setupNeeded:
            self.init(
                symbol: "checklist", tint: .secondary, title: "Finish setting up Leash",
                text: "Nothing is counted or blocked yet.", button: "Continue Setup", action: openSetup)
        case .paused(let pause):
            self.init(
                symbol: "pause.circle", tint: .secondary, title: Wording.current.pauseTitle(pause),
                text: "Leash isn't counting or blocking. Your carrier still is.", button: "Resume Now"
            ) {
                Task { await control.pause(nil) }
            }
        case .loading, .checkingNetwork, .notConnected, .unidentified, .notPlan, .onPlan:
            return nil
        }
    }
}
