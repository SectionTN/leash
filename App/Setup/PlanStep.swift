import LeashCore
import SwiftUI

/// Step 3: marks the network the Mac is on as a plan, or says why it can't yet. Skip for Now is there in every case.
struct PlanStep: View {
    let control: FilterControl
    let marked: (UUID) -> Void
    let skip: () -> Void
    @State private var drafts = NetworkPlanDrafts()
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !control.connected {
                Text("You're not connected").bold()
                Text("Join your hotspot or Wi‑Fi, then come back to this step.")
                buttons {}
            } else if control.reachable == true, let network = control.snapshot?.network {
                // The extension's answer decides, since the app's own copy of the plans can be the one that was lost.
                if control.snapshot?.planID != nil {
                    Text("This network already has a data plan").bold()
                    let held = control.configuration.plans.first { $0.id == control.snapshot?.planID }
                    if let plan = held ?? control.configuration.plans.first(where: { $0.covers(network) }) {
                        Text("It's part of \(plan.name).")
                    }
                    buttons {
                        // Only a plan the app holds can be edited, so a lost copy shows no button that does nothing.
                        if let held {
                            Button("Edit Data Plan…") {
                                let route = MainRoute(plan: held.id, editing: true)
                                WindowPresenter.show(.main, route: route, using: openWindow)
                            }
                        }
                    }
                } else {
                    MarkPlanView(
                        control: control, network: network, draft: $drafts[network], cancelTitle: "Skip for Now",
                        marked: marked, cancel: skip
                    )
                    .id(network)
                }
            } else {
                Text("Leash can't identify this network").bold()
                Text("Leash can't tell which network this is yet. Wait a moment or reconnect.")
                buttons { Button("Try Again") { Task { await control.refresh() } } }
            }
        }
    }

    private func buttons(@ViewBuilder trailing: () -> some View) -> some View {
        HStack {
            Button("Skip for Now", action: skip).keyboardShortcut(.cancelAction)
            Spacer()
            trailing()
        }
    }
}
