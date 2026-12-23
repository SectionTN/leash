import LeashCore
import SwiftUI

/// Adds a data plan for the network the Mac is on, or adds that network to a data plan Leash has.
struct AddPlanSheet: View {
    let control: FilterControl
    let expected: NetworkID
    @Environment(\.dismiss) private var dismiss
    @State private var kind = Kind.new
    @State private var draft = PlanDraft()
    @State private var chosen: UUID?

    @State private var choosingFor: UUID?
    @State private var chosenApps: Set<AppKey> = []
    @State private var saving = false
    @State private var failed = false

    private enum Kind {
        case new, join
    }

    /// Only while Leash responds, since an older answer may name a network the Mac has left.
    private var network: NetworkID? {
        control.reachable == true && control.snapshot?.network == expected ? expected : nil
    }

    private var owner: Plan? {
        network.flatMap { network in control.configuration.plans.first { $0.covers(network) } }
    }

    private var targets: [Plan] { network.map { control.configuration.plans(accepting: $0) } ?? [] }

    /// Add to a Data Plan needs a plan to add to.
    private var joining: Bool { kind == .join && !targets.isEmpty }

    private var target: Plan? { targets.first { $0.id == chosen } ?? targets.first }

    private var canAdd: Bool {
        guard network != nil, owner == nil else { return false }
        return joining ? target != nil : draft.isValid() && !draft.usageNeedsReview(at: control.now)
    }

    var body: some View {
        if let id = choosingFor {
            if let plan = control.configuration.plans.first(where: { $0.id == id }), control.policy(for: id) == .block {
                VStack(alignment: .leading, spacing: 20) {
                    SetupScene(moment: .asks, now: control.now).frame(height: 150).clipShape(.rect(cornerRadius: 18))
                    ChooseAppsView(control: control, planID: id, planName: plan.name, chosen: $chosenApps) { dismiss() }
                }
                .padding(20).frame(width: PlanStrip.sheetWidth).fixedSize(horizontal: false, vertical: true)
            } else {
                Color.clear.frame(width: PlanStrip.sheetWidth, height: 1).onAppear { dismiss() }
            }
        } else {
            form
        }
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 0) {
            PlanStrip(
                title: "Add Data Plan", sum: canAddHere && !joining ? draft.sum(now: control.now) : nil, pose: .stand
            )
            .padding([.horizontal, .top], 20)
            HStack {
                networkLine.frame(maxWidth: .infinity, alignment: .leading)
                if canAddHere, !targets.isEmpty {
                    Picker("Add Data Plan", selection: $kind) {
                        Text("New Data Plan").tag(Kind.new)
                        Text("Add to a Data Plan").tag(Kind.join)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                }
            }
            .padding(.top, 14)
            .padding(.horizontal, 24)
            if canAddHere {
                Form {
                    if joining { joinSection } else { newSection }
                }
                .formStyle(.grouped)
                .textFieldStyle(.roundedBorder)
                .scrollContentBackground(.hidden)
                .scrollDisabled(true)
                .fixedSize(horizontal: false, vertical: true)
            }
            if failed && (joining || !draft.usageNeedsReview(at: control.now)) {
                Text("Leash couldn't save this change. Check the network and try again.")
                    .foregroundStyle(.red)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 12)
            }
            HStack(spacing: 8) {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(joining ? "Add to Data Plan" : "Add Data Plan") { add() }
                    .keyboardShortcut(.defaultAction)
                    .inkPill()
                    .disabled(!canAdd)
            }
            .lightPill()
            .controlSize(.large)
            .padding([.horizontal, .bottom], 20)
            .padding(.top, canAddHere ? 0 : 20)
        }
        .frame(width: PlanStrip.sheetWidth)
        .disabled(saving)
        // With nothing left to add to, the choice goes back to a new plan so it can't come back on its own.
        .onChange(of: targets.isEmpty) { _, empty in
            if empty { kind = .new }
        }
    }

    private var canAddHere: Bool { network != nil && owner == nil }

    @ViewBuilder private var networkLine: some View {
        if control.reachable == nil {
            ProgressView("Checking the network…")
        } else if control.reachable == false {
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
        } else if control.snapshot?.network != nil {
            Text("The network changed. Reconnect to the original network to add this plan.")
                .fixedSize(horizontal: false, vertical: true)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Text("Leash can't identify this network").bold()
                Text("Leash can't tell which network this is yet. Wait a moment or reconnect.")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var newSection: some View {
        PlanForm(
            draft: $draft, now: control.now,
            defaultPolicy: control.snapshot?.followsPlanPolicy == true ? control.newAppPolicy : nil,
            note: (draft.newApps ?? control.newAppPolicy).planNote)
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

    private func add() {
        guard let network, canAdd, !saving else { return }
        saving = true
        failed = false
        let joiningPlan = joining ? target?.id : nil
        Task { [draft] in
            defer { saving = false }
            if let joiningPlan {
                if await control.addNetwork(network, to: joiningPlan) { dismiss() } else { failed = true }
            } else {
                let id = await control.markPlan(network, draft: draft) { saved in
                    if control.policy(for: saved) == .block { choosingFor = saved } else { dismiss() }
                }
                if id == nil { failed = true }
            }
        }
    }
}
