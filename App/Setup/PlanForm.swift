import LeashCore
import SwiftUI

/// The plan's fields as one form section, with a note under them. Already used can be turned off.
struct PlanForm: View {
    @Binding var draft: PlanDraft
    let now: Date
    var defaultPolicy: NewAppPolicy?
    var usedEnabled = true
    /// Leash's own count, shown while Already used is empty.
    var usedPrompt: String?
    /// Gives way to the message about a figure from another period.
    var note: String?
    @FocusState private var editingDuration: Bool

    var body: some View {
        Section {
            TextField("Name", text: $draft.name)
            TextField("Data in the plan (GB)", text: $draft.sizeText)
                .accessibilityLabel("Data in the plan, in gigabytes")
            TextField("Renews every (days)", text: $draft.periodText)
                .focused($editingDuration)
                .onSubmit { draft.finishEditingDuration() }
                .onChange(of: editingDuration) { _, editing in
                    if !editing { draft.finishEditingDuration() }
                }
            DatePicker("Started on", selection: $draft.startDate, displayedComponents: .date)
            TextField(
                "Already used (GB)",
                text: Binding(get: { draft.usedText }, set: { draft.setUsedText($0, at: Date()) }),
                prompt: usedPrompt.map { Text($0) }
            )
            .accessibilityLabel("Already used, in gigabytes")
            .disabled(!usedEnabled)
            if let defaultPolicy {
                Picker("New apps", selection: $draft.newApps) {
                    Text(defaultPolicy == .block ? "Default (Block)" : "Default (Allow)").tag(NewAppPolicy?.none)
                    ForEach(NewAppPolicy.allCases, id: \.self) { Text($0.title).tag(Optional($0)) }
                }
            }
        } footer: {
            if draft.usageNeedsReview(at: now) {
                Text(PlanEditFailure.periodChanged.message)
                    .fixedSize(horizontal: false, vertical: true)
            } else if let note {
                Text(note)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
