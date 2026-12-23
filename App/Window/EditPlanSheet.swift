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
    @State private var review = false
    @State private var saving = false
    @State private var saveFailure: PlanEditFailure?
    /// The fields and networks need more room than the sheet gives them.
    @State private var scrolls = false

    init(control: FilterControl, planID: UUID, close: @escaping () -> Void) {
        self.control = control
        self.planID = planID
        self.close = close
        let plan = control.configuration.plans.first { $0.id == planID }
        _draft = State(initialValue: plan.map { PlanDraft(plan: $0) } ?? PlanDraft())
        _opened = State(initialValue: plan)
    }

    private var plan: Plan? { control.configuration.plans.first { $0.id == planID } ?? opened }

    private var rows: [PlanNetworkRow] {
        guard let plan else { return [] }
        let current = control.reachable == true ? control.snapshot?.network : nil
        return plan.with(networks: plan.networks.subtracting(removed)).networkRows(current: current)
    }

    var body: some View {
        if let plan {
            let edited = draft.revising(plan, now: control.now, calendar: .leash)
            PeriodReader(control: control, plan: edited) { reading in
                editor(plan: plan, edited: edited, reading: reading)
            }
        }
    }

    /// Today's part of the plan's data, for the plan the Mac is on and for a saved one.
    private func usedToday(_ reading: PeriodReading) -> Bytes? {
        reading.source == .live ? control.lastDigest?.used : reading.saved?.today
    }

    private func usage(for plan: Plan, reading: PeriodReading) -> Bytes? {
        guard reading.source == .live else { return reading.saved?.used(for: plan) }
        guard let digest = control.lastDigest, let period = digest.period,
            plan.period(containing: control.now, calendar: .leash).matches(period, calendar: .leash)
        else { return nil }
        return digest.periodUsed
    }

    private func editor(plan: Plan, edited: Plan, reading: PeriodReading) -> some View {
        let used = usage(for: edited, reading: reading)
        let current = draft.usageMatches(edited, at: control.now, calendar: .leash)
        let canSave = draft.isValid() && current && (draft.used() == nil || reading.canCorrect)
        return VStack(alignment: .leading, spacing: 0) {
            PlanStrip(
                title: "Edit Data Plan",
                sum: draft.sum(editing: plan, counted: used, today: usedToday(reading), now: control.now), pose: .sit
            )
            .padding([.horizontal, .top], 20)
            Form {
                PlanForm(
                    draft: $draft, now: control.now,
                    defaultPolicy: control.snapshot?.followsPlanPolicy == true ? control.newAppPolicy : nil,
                    usedEnabled: reading.canCorrect || !draft.usedText.isEmpty,
                    usedPrompt: used.map { PlanDraft.usedHint($0) },
                    note: reading.note ?? "Change this figure to match your carrier's number if it differs."
                )
                if reading.state == .failed {
                    Button("Try Again") { reading.retry() }
                }
                if !reading.canCorrect && !draft.usedText.isEmpty {
                    Text("Clear Already used to save your other changes without updating usage.")
                        .font(.callout).foregroundStyle(.secondary)
                }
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
            .textFieldStyle(.roundedBorder)
            .scrollContentBackground(.hidden)
            // Two networks fit. More of them scroll, so the buttons stay on a small screen.
            .frame(maxHeight: 470)
            .fixedSize(horizontal: false, vertical: true)
            .onScrollGeometryChange(for: Bool.self) {
                $0.contentSize.height > $0.containerSize.height + 1
            } action: {
                scrolls = $1
            }
            .overlay(alignment: .bottom) { if scrolls { Divider() } }
            if let saveFailure {
                Label {
                    Text(saveFailure.message).fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red)
                }
                .font(.callout)
                .padding(.horizontal, 24)
                .padding(.bottom, 12)
            }
            HStack(spacing: 8) {
                Button("Remove Data Plan…", role: .destructive) { confirmingRemoval = true }.foregroundStyle(.red)
                Spacer()
                Button("Cancel") { close() }.keyboardShortcut(.cancelAction)
                Button("Save") {
                    if control.policy(for: plan.id) == .allowAndCount,
                        (draft.newApps ?? control.newAppPolicy) == .block, draft.newApps != plan.newApps
                    {
                        review = true
                    } else {
                        save(plan, source: reading.source)
                    }
                }
                .keyboardShortcut(.defaultAction)
                .inkPill()
                .disabled(!canSave)
            }
            .lightPill()
            .controlSize(.large)
            .padding([.horizontal, .bottom], 20)
            .padding(.top, scrolls ? 14 : 0)
        }
        .onChange(of: draft) { saveFailure = nil }
        .onChange(of: removed) { saveFailure = nil }
        .disabled(saving)
        .frame(width: PlanStrip.sheetWidth)
        .sheet(isPresented: $review) {
            PolicyReview(control: control, plans: [plan]) { choices in
                save(plan, source: reading.source, allowing: choices)
            }
        }
        .alert("Remove this data plan?", isPresented: $confirmingRemoval) {
            Button("Remove Data Plan", role: .destructive) { remove() }
            Button("Cancel", role: .cancel) {}.keyboardShortcut(.defaultAction)
        } message: {
            Text("Leash stops counting and blocking on its networks, and deletes its app rules and the data you added.")
        }
    }

    private func save(_ plan: Plan, source: PeriodSource, allowing choices: [UUID: Set<AppKey>] = [:]) {
        guard !saving else { return }
        saving = true
        saveFailure = nil
        Task {
            saveFailure = await control.editPlan(
                plan, draft: draft, removing: removed, source: source, allowing: choices, saved: close)
            saving = false
        }
    }

    private func remove() {
        let (control, planID) = (control, planID)
        Task { await control.removePlan(planID) }
        close()
    }
}

extension PlanEditFailure {
    var message: String {
        switch self {
        case .invalidFields: "Check the plan name, data amount and billing dates."
        case .planChanged: "This plan changed while you were editing it. Reopen the plan to see the latest settings."
        case .periodChanged: "The billing period changed. Enter the new total or clear Already used."
        case .networkChanged: "Your network changed. Check the latest usage before saving again."
        case .usageChanged: "Leash updated the usage for this plan. Check the new total and try again."
        case .offline: "Leash couldn't reach its extension. Wait for it to reconnect and try again."
        case .unsupportedUsage: "To update usage, reinstall the extension in Settings > Setup."
        case .savingUsage: "Leash is still saving usage. Try again in a few seconds."
        case .usageStorage: "Leash couldn't save usage. Check the available disk space and try again."
        case .historyRefused: "Leash couldn't read this plan's usage. Try again or clear Already used."
        case .unsupportedPolicy:
            "To change how this plan handles new apps, reinstall the extension in Settings > Setup."
        case .lastNetwork: "Keep at least one network in this plan."
        case .saveFailed: "Leash couldn't save this plan. Check the available disk space and try again."
        case .incompleteEdit(removingNetworks: true):
            "Leash saved the plan but couldn't update usage or remove networks. Check the total and try again."
        case .incompleteEdit(removingNetworks: false):
            "Leash saved the plan but couldn't update usage. Check the total and try again."
        }
    }
}
