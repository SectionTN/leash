import LeashCore
import SwiftUI

/// How far saving a new plan has come. Its fields and its buttons both follow it.
enum PlanMarking {
    case editing, saving, failed
}

/// Cancels a new plan or saves it.
struct MarkPlanButtons: View {
    let control: FilterControl
    let network: NetworkID
    let draft: PlanDraft
    @Binding var marking: PlanMarking
    let cancelTitle: String
    var marked: ((UUID) -> Void)? = nil
    let cancel: () -> Void

    var body: some View {
        HStack {
            Button(cancelTitle, action: cancel).keyboardShortcut(.cancelAction).disabled(marking == .saving)
            Spacer()
            Button("Add Data Plan", action: mark)
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(!draft.isValid() || draft.usageNeedsReview(at: control.now) || marking == .saving)
        }
    }

    private func mark() {
        guard marking != .saving, draft.isValid() else { return }
        marking = .saving
        Task { [draft] in
            let id = await control.markPlan(network, draft: draft, marked: marked)
            marking = id == nil ? .failed : .editing
        }
    }
}
