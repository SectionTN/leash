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
            Text("Is this the network with the data limit? Tell Leash about its plan.")
            if network.interfaceType == .other {
                Text("You're on this network.")
            } else {
                Text("You're on **\(network.interfaceType.displayName)**.")
            }
            Form { PlanForm(draft: $draft) }
            if let line = draft.sumLine(now: Date(), wording: .current) {
                Text(line).bold().monospacedDigit()
            }
            Text(
                "New apps are blocked on this network until you allow them. What your Mac needs to stay online keeps working."
            )
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button(cancelTitle, action: cancel).keyboardShortcut(.cancelAction)
                Spacer()
                Button("Add Data Plan", action: mark)
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .disabled(!draft.isValid() || marking)
            }
        }
    }

    private func mark() {
        guard let periodDays = draft.periodDays, draft.isValid() else { return }
        Task {
            marking = true
            await control.markPlan(
                network, name: draft.trimmedName, size: draft.size, periodDays: periodDays, startDay: draft.startDay,
                usedSoFar: draft.used())
            marking = false
        }
    }
}
