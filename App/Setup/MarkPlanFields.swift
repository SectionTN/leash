import LeashCore
import SwiftUI

/// What a new plan on the Mac's network needs, with the day's sum and what happens to new apps.
struct MarkPlanFields: View {
    let control: FilterControl
    let network: NetworkID
    @Binding var draft: PlanDraft
    let marking: PlanMarking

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
                    draft: $draft, now: control.now,
                    defaultPolicy: control.snapshot?.followsPlanPolicy == true ? control.newAppPolicy : nil)
            }
            if let line = draft.sumLine(now: control.now, wording: .current) {
                Text(line).bold().monospacedDigit()
            }
            Text((draft.newApps ?? control.newAppPolicy).planNote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if marking == .failed && !draft.usageNeedsReview(at: control.now) {
                Text("Leash couldn't save this plan. Check the network and try again.")
                    .foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
