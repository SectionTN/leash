import LeashCore
import SwiftUI

/// The plan form for the network the Mac is on, shared by setup's step 3 and the popover's Mark as Plan….
struct MarkPlanView: View {
    let control: FilterControl
    let network: NetworkID
    let cancelTitle: String
    let cancel: () -> Void
    @State private var draft = PlanDraft()
    @State private var marking = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Is this the network with the data limit? Tell Leash about the plan.")
            Text("You're on **\(network.interfaceType.displayName)** · router \(network.gatewayMAC)")
            PlanForm(draft: $draft)
            Text(
                "New apps are blocked on this network until you allow them. DNS, certificate checks, push and time keep working."
            )
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button(cancelTitle, action: cancel).keyboardShortcut(.cancelAction)
                Spacer()
                Button("Mark as Plan", action: mark)
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .disabled(!draft.isValid || marking)
            }
        }
    }

    private func mark() {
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
