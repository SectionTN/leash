import LeashCore
import SwiftUI

/// The plan form for the network the Mac is on, shared by setup's step 3 and the popover's Mark as Plan….
struct MarkPlanView: View {
    let control: FilterControl
    let network: NetworkID
    let cancelTitle: String
    var marked: ((UUID) -> Void)? = nil
    let cancel: () -> Void
    @State private var draft = PlanDraft()
    @State private var marking = false
    @State private var failed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Is this the network with the data limit? Tell Leash about its plan.")
            if network.interfaceType == .other {
                Text("You're on this network.")
            } else {
                Text("You're on **\(network.interfaceType.displayName)**.")
            }
            Form {
                PlanForm(
                    draft: $draft,
                    defaultPolicy: control.snapshot?.followsPlanPolicy == true ? control.newAppPolicy : nil)
            }
            if let line = draft.sumLine(now: Date(), wording: .current) {
                Text(line).bold().monospacedDigit()
            }
            Text((draft.newApps ?? control.newAppPolicy).planNote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if failed {
                Text("Leash couldn't save this plan. Check the network and try again.")
                    .foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Button(cancelTitle, action: cancel).keyboardShortcut(.cancelAction).disabled(marking)
                Spacer()
                Button("Add Data Plan", action: mark)
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .disabled(!draft.isValid() || marking)
            }
        }
    }

    private func mark() {
        guard !marking, let periodDays = draft.periodDays, draft.isValid() else { return }
        marking = true
        failed = false
        Task {
            let id = await control.markPlan(
                network, name: draft.trimmedName, size: draft.size, periodDays: periodDays, startDay: draft.startDay,
                usedSoFar: draft.used(), newApps: draft.newApps, marked: marked)
            failed = id == nil
            marking = false
        }
    }
}
