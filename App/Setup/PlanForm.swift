import LeashCore
import SwiftUI

/// The plan's fields as one form section. Already used can be turned off, with a note under it.
struct PlanForm: View {
    @Binding var draft: PlanDraft
    var usedEnabled = true
    /// Leash's own count, shown while Already used is empty.
    var usedPrompt: String?
    var usedNote: String?

    var body: some View {
        Section {
            TextField("Name", text: $draft.name)
            TextField("Data in the plan (GB)", text: $draft.sizeText)
            TextField("Renews every (days)", text: $draft.periodText)
            DatePicker("Started on", selection: $draft.startDate, displayedComponents: .date)
            TextField("Already used (GB)", text: $draft.usedText, prompt: usedPrompt.map { Text($0) })
                .disabled(!usedEnabled)
        } footer: {
            if let usedNote {
                Text(usedNote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
