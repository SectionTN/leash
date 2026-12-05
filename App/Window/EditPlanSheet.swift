import LeashCore
import SwiftUI

/// Edits a data plan's fields and networks, or removes it. Closes itself when the plan goes away.
struct EditPlanSheet: View {
    let control: FilterControl
    let plan: UUID
    @Environment(\.dismiss) private var dismiss
    @State private var closed = false

    var body: some View {
        PlanEditor(control: control, planID: plan, close: { close() })
            .id(plan)
            .onChange(of: control.configuration.plans.contains { $0.id == plan }, initial: true) { _, exists in
                if !exists { close() }
            }
    }

    /// Once, so a save or a removal that also takes the plan away doesn't dismiss twice.
    private func close() {
        guard !closed else { return }
        closed = true
        dismiss()
    }
}

/// The sheet's fields, made once per plan so text typed for one plan never shows for another.
private struct PlanEditor: View {
    let control: FilterControl
    let planID: UUID
    let close: () -> Void
    @State private var draft: PlanDraft
    /// Taken out on Save, so Cancel keeps every network.
    @State private var removed: Set<NetworkID> = []
    /// The plan as the sheet opened, so its rows stay while a removal elsewhere closes the sheet.
    @State private var opened: Plan?
    @State private var confirmingRemoval = false

    init(control: FilterControl, planID: UUID, close: @escaping () -> Void) {
        self.control = control
        self.planID = planID
        self.close = close
        let plan = control.configuration.plans.first { $0.id == planID }
        _draft = State(initialValue: plan.map { PlanDraft(plan: $0) } ?? PlanDraft())
        _opened = State(initialValue: plan)
    }

    private var plan: Plan? { control.configuration.plans.first { $0.id == planID } ?? opened }

    /// Leash has a count to correct only for the plan the Mac is on, while Leash responds.
    private var canSetUsed: Bool { control.currentPlanID == planID }

    private var rows: [PlanNetworkRow] {
        guard let plan else { return [] }
        let current = control.reachable == true ? control.snapshot?.network : nil
        return plan.with(networks: plan.networks.subtracting(removed)).networkRows(current: current)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Edit Data Plan")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
                .padding([.horizontal, .top], 20)
            Form {
                PlanForm(
                    draft: $draft, usedEnabled: canSetUsed,
                    usedPrompt: canSetUsed ? control.lastDigest?.periodUsed.map { PlanDraft.usedHint($0) } : nil,
                    usedNote: canSetUsed
                        ? "Leash's own count. Change it to match your carrier's number if they ever differ."
                        : "Join this data plan's network to change it.")
                Section("Networks in this data plan") {
                    ForEach(rows) { row in
                        LabeledContent {
                            Button("Remove") { removed.insert(row.network) }
                                .disabled(!row.canRemove)
                                .accessibilityLabel("Remove \(row.name)")
                        } label: {
                            Text(row.name)
                            if let detail = row.detail { Text(detail) }
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(width: 440)
        .toolbar {
            ToolbarItem(placement: .destructiveAction) {
                Button("Remove Data Plan…", role: .destructive) { confirmingRemoval = true }
            }
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { close() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { save() }.disabled(!draft.isValid(usedEnabled: canSetUsed))
            }
        }
        .alert("Remove this data plan?", isPresented: $confirmingRemoval) {
            Button("Remove Data Plan", role: .destructive) { remove() }
            Button("Cancel", role: .cancel) {}.keyboardShortcut(.defaultAction)
        } message: {
            Text("Leash stops counting and blocking on its networks, and deletes its app rules and the data you added.")
        }
    }

    /// The sheet closes at once, since the edit is saved before Leash is told.
    private func save() {
        guard let periodDays = draft.periodDays, draft.isValid(usedEnabled: canSetUsed) else { return }
        let (control, planID, removed) = (control, planID, removed)
        let (name, size, startDay) = (draft.trimmedName, draft.size, draft.startDay)
        let used = draft.used(usedEnabled: canSetUsed)
        Task {
            // The new figure goes in first, while this Mac is still on one of the plan's networks.
            await control.editPlan(
                planID, name: name, size: size, periodDays: periodDays, startDay: startDay, usedSoFar: used)
            for network in removed { _ = await control.removeNetwork(network, from: planID) }
        }
        close()
    }

    private func remove() {
        let (control, planID) = (control, planID)
        Task { await control.removePlan(planID) }
        close()
    }
}
