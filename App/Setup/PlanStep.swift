import LeashCore
import SwiftUI

/// Step 3: marks the network the Mac is on as a plan, or says why it can't yet. Skip for Now is there in every case.
struct PlanStep: View {
    let control: FilterControl
    let skip: () -> Void
    @Environment(\.openWindow) private var openWindow
    @State private var draft = PlanDraft()
    @State private var marking = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !control.connected {
                Text("You're not connected").bold()
                Text("Join your hotspot or router, then come back to this step.")
                buttons {}
            } else if let network = control.snapshot?.network {
                // The extension's answer decides, since the app's own copy of the plans can be the one that was lost.
                if control.snapshot?.planID != nil {
                    Text("This network already has a plan").bold()
                    if let plan = control.configuration.plans.first(where: { $0.covers(network) }) {
                        Text("It's part of \(plan.name).")
                    }
                    buttons { Button("Edit Plan…") { WindowPresenter.show(.main, using: openWindow) } }
                } else {
                    form(for: network)
                }
            } else {
                Text("Leash can't identify this network").bold()
                Text("It knows a network by its router, and can't see one here yet. Wait a moment or reconnect.")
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

    private func form(for network: NetworkID) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Is this the network with the data limit? Tell Leash about the plan.")
            Text("You're on **\(network.interfaceType.displayName)** · router \(network.gatewayMAC)")
            PlanForm(draft: $draft)
            Text(
                "New apps are blocked on this network until you allow them. DNS, certificate checks, push and time keep working."
            )
            .foregroundStyle(.secondary)
            buttons {
                Button("Mark as Plan") { mark(network) }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .disabled(!draft.isValid || marking)
            }
        }
    }

    private func mark(_ network: NetworkID) {
        guard let periodDays = draft.periodDays, draft.isValid else { return }
        Task {
            marking = true
            await control.markPlan(
                network, name: draft.name.trimmingCharacters(in: .whitespaces), size: draft.size,
                periodDays: periodDays, startDay: draft.startDay, usedSoFar: draft.used)
            marking = false
        }
    }
}
