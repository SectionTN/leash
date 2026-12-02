import LeashCore
import SwiftUI

/// The plan's fields, with the line that works the allowance out as the user types.
struct PlanForm: View {
    @Binding var draft: PlanDraft

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Form {
                TextField("Name", text: $draft.name)
                TextField("Data in the plan (GB)", text: $draft.sizeText)
                TextField("Renews every (days)", text: $draft.periodText)
                DatePicker("Started on", selection: $draft.startDate, displayedComponents: .date)
                TextField("Already used (GB)", text: $draft.usedText)
            }
            if let line = draft.sumLine(now: Date(), wording: .current) {
                Text(line).bold().monospacedDigit()
            }
        }
    }
}
