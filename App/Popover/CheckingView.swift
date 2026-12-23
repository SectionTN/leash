import SwiftUI

/// The dog waits while Leash loads or checks the network. The words wait 300 ms, so a quick answer never flashes them.
struct CheckingView: View {
    /// Checking a network says so, loading says nothing yet.
    let checking: Bool
    let control: FilterControl
    let actions: PopoverActions
    @State private var shown = false

    var body: some View {
        let explains = checking && shown
        PopoverFrame(actions: actions) {
            StatusCard(
                title: explains ? "Checking this network..." : "Leash",
                message: explains ? "Apps keep working while Leash checks. It takes a few seconds." : "",
                busy: shown, control: control, actions: actions)
        }
        .task {
            try? await Task.sleep(for: .milliseconds(300))
            shown = true
        }
    }
}
