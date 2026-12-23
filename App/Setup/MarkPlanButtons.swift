import LeashCore
import SwiftUI

/// How far saving a new plan has come.
enum PlanMarking {
    case editing, saving, failed
}

/// Cancels a new plan or saves it, and says when that failed.
struct MarkPlanButtons: View {
    let control: FilterControl
    let network: NetworkID
    let draft: PlanDraft
    @Binding var marking: PlanMarking
    let cancelTitle: String
    var marked: ((UUID) -> Void)? = nil
    let cancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if marking == .failed && !draft.usageNeedsReview(at: control.now) {
                Text("Leash couldn't save this plan. Check the network and try again.")
                    .foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 8) {
                Button(cancelTitle, action: cancel).keyboardShortcut(.cancelAction).disabled(marking == .saving)
                Spacer()
                Button("Add Data Plan", action: mark)
                    .keyboardShortcut(.defaultAction)
                    .inkPill()
                    .disabled(!draft.isValid() || draft.usageNeedsReview(at: control.now) || marking == .saving)
            }
            .lightPill()
            .controlSize(.large)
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
