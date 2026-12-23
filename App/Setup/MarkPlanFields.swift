import LeashCore
import SwiftUI

/// What a new plan on the Mac's network needs.
struct MarkPlanFields: View {
    let control: FilterControl
    let network: NetworkID
    @Binding var draft: PlanDraft
    /// Where the question starts, with the fields under it across the whole width.
    var indent: CGFloat = 0
    /// Ends with the day's sum and what happens to new apps. A day card takes their place.
    var explains = true

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            question.fixedSize(horizontal: false, vertical: true).padding(.leading, indent)
            Form {
                PlanForm(
                    draft: $draft, now: control.now,
                    defaultPolicy: control.snapshot?.followsPlanPolicy == true ? control.newAppPolicy : nil)
            }
            if explains {
                if let line = draft.sumLine(now: control.now, wording: .current) {
                    Text(line).bold().monospacedDigit()
                }
                Text((draft.newApps ?? control.newAppPolicy).planNote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var question: Text {
        let ask = "Is this the network with the data limit? Tell Leash about its plan."
        return network.interfaceType == .other
            ? Text("\(ask) You're on this network.")
            : Text("\(ask) You're on \(Text(network.interfaceType.displayName).bold()).")
    }
}
