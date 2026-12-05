import LeashCore
import SwiftUI

/// Adds a data plan for the network the Mac is on, or adds that network to a data plan Leash has.
struct AddPlanSheet: View {
    let control: FilterControl
    @Environment(\.dismiss) private var dismiss
    @State private var kind = Kind.new
    @State private var draft = PlanDraft()
    @State private var chosen: UUID?

    private enum Kind {
        case new, join
    }

    /// Only while Leash responds, since an older answer may name a network the Mac has left.
    private var network: NetworkID? { control.reachable == true ? control.snapshot?.network : nil }

    private var owner: Plan? {
        network.flatMap { network in control.configuration.plans.first { $0.covers(network) } }
    }

    private var targets: [Plan] { network.map { control.configuration.plans(accepting: $0) } ?? [] }

    /// Add to a Data Plan needs a plan to add to.
    private var joining: Bool { kind == .join && !targets.isEmpty }

    private var target: Plan? { targets.first { $0.id == chosen } ?? targets.first }

    private var canAdd: Bool {
        guard network != nil, owner == nil else { return false }
        return joining ? target != nil : draft.isValid()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Add Data Plan")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
                .padding([.horizontal, .top], 20)
            Form {
                Section {
                    networkLine
                    if canAddHere, !targets.isEmpty {
                        Picker("Add Data Plan", selection: $kind) {
                            Text("New Data Plan").tag(Kind.new)
                            Text("Add to a Data Plan").tag(Kind.join)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                    }
                }
                if canAddHere {
                    if joining { joinSection } else { newSections }
                }
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(width: 440)
        // With nothing left to add to, the choice goes back to a new plan so it can't come back on its own.
        .onChange(of: targets.isEmpty) { _, empty in
            if empty { kind = .new }
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(joining ? "Add to Data Plan" : "Add Data Plan") { add() }.disabled(!canAdd)
            }
        }
    }

    private var canAddHere: Bool { network != nil && owner == nil }

    @ViewBuilder private var networkLine: some View {
        if control.reachable != true {
            VStack(alignment: .leading, spacing: 4) {
                Text("Leash stopped responding").bold()
                Text("Once it responds again, it can tell which network this is.").foregroundStyle(.secondary)
            }
        } else if let network {
            if let owner {
                VStack(alignment: .leading, spacing: 4) {
                    Text("This network already has a data plan").bold()
                    Text("It's part of \(owner.name).").foregroundStyle(.secondary)
                }
            } else if network.interfaceType == .other {
                Text("You're on this network.")
            } else {
                Text("You're on **\(network.interfaceType.displayName)**.")
            }
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Text("Leash can't identify this network").bold()
                Text("Leash can't tell which network this is yet. Wait a moment or reconnect.")
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private var newSections: some View {
        PlanForm(draft: $draft)
        Section {
            if let line = draft.sumLine(now: Date(), wording: .current) {
                Text(line).bold().monospacedDigit()
            }
        } footer: {
            Text(
                "New apps are blocked on this network until you allow them. What your Mac needs to stay online keeps working."
            )
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var joinSection: some View {
        Section {
            Picker("Data plan", selection: Binding(get: { target?.id }, set: { chosen = $0 })) {
                ForEach(targets) { plan in
                    Text(plan.name).tag(Optional(plan.id))
                }
            }
        } footer: {
            Text(
                "Use this when the same phone or router shows up a second way, such as over USB as well as Wi\u{2011}Fi. Both then share one daily amount and one set of app rules."
            )
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The sheet closes at once, since the change is saved before Leash is told.
    private func add() {
        guard let network, canAdd else { return }
        let control = control
        if joining, let planID = target?.id {
            Task { _ = await control.addNetwork(network, to: planID) }
        } else if let periodDays = draft.periodDays {
            let (name, size, startDay, used) = (draft.trimmedName, draft.size, draft.startDay, draft.used())
            Task {
                await control.markPlan(
                    network, name: name, size: size, periodDays: periodDays, startDay: startDay, usedSoFar: used)
            }
        }
        dismiss()
    }
}
