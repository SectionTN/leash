import LeashCore
import SwiftUI

/// The development window: the filter, this network, its plan, and the apps seen on it today.
struct DebugView: View {
    let control: FilterControl
    @State private var planSheet: PlanSheetMode?
    @State private var confirmingRemoval = false

    var body: some View {
        Form {
            if let problem = control.storeProblem {
                Section {
                    Label {
                        Text("\(problem) The extension keeps its current plan until you change something here.")
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
                    }
                }
            }
            filterSection
            networkSection
            if let plan {
                planSection(plan)
                appsSection
            }
            Section {
                Text(control.status).font(.callout.monospaced()).foregroundStyle(.secondary).textSelection(.enabled)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 560, minHeight: 480)
        .navigationSubtitle(countingTitle)
        .sheet(item: $planSheet) { PlanSheet(mode: $0, control: control) }
        .confirmationDialog("Remove this plan?", isPresented: $confirmingRemoval) {
            Button("Remove Plan", role: .destructive) { Task { await control.removePlan() } }
        } message: {
            Text("Leash stops counting and blocking on this network, and deletes the plan's app rules and top-ups.")
        }
        .task {
            guard !control.scripted else { return }
            await control.loadState()
            control.followFilterChanges()
            while !Task.isCancelled {
                await control.refresh()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private var plan: Plan? {
        control.snapshot?.planID.flatMap { id in control.configuration.plans.first { $0.id == id } }
    }

    private var countingTitle: String {
        switch control.snapshot?.counting {
        case .packets: "Counting packets"
        case .statistics: "Counting from statistics"
        case .off: "Not counting"
        case nil: "Extension unreachable"
        }
    }

    private var filterSection: some View {
        Section {
            Toggle(
                "Content Filter",
                isOn: Binding(get: { control.filterEnabled }, set: { on in Task { await control.setEnabled(on) } })
            )
            .toggleStyle(.switch)
            LabeledContent("Extension") {
                Button("Install or Update") { Task { await control.activate() } }
            }
        }
    }

    private var networkSection: some View {
        Section("This Network") {
            if let network = control.snapshot?.network {
                LabeledContent("Interface", value: network.interfaceType.label)
                LabeledContent("Router", value: network.gatewayMAC).monospacedDigit()
                if plan == nil, !control.configuration.plans.contains(where: { $0.covers(network) }) {
                    Button("Mark as Plan…") { planSheet = .mark(network) }
                }
            } else {
                Text(networkMessage).foregroundStyle(.secondary)
            }
        }
    }

    private var networkMessage: String {
        if control.snapshot == nil { return "The filter extension isn't reachable." }
        if !control.filterEnabled { return "Turn on the filter to identify this network." }
        return "Leash can't identify this network."
    }

    private func planSection(_ plan: Plan) -> some View {
        Section(plan.name) {
            if let snapshot = control.snapshot, let limit = snapshot.todayLimit {
                LabeledContent("Today", value: "\(bytes(snapshot.todayTotal.total)) of \(bytes(limit))")
                // A day with nothing left shows a full bar.
                ProgressView(
                    value: limit > 0 ? Double(min(snapshot.todayTotal.total, limit)) : 1, total: Double(max(limit, 1))
                )
                .accessibilityLabel("Today's allowance used")
            }
            if let snapshot = control.snapshot, let period = snapshot.period {
                let used = period.usedBeforeToday.saturatingAdd(snapshot.todayTotal.total)
                let left =
                    period.daysLeft == 1 ? "today is the last day" : "\(period.daysLeft) days left, today included"
                LabeledContent("This Period", value: "\(bytes(used)) of \(bytes(plan.size)), \(left)")
            }
            HStack {
                Button("Add \(bytes(.defaultTopUp)) for Today") { Task { await control.addTopUp() } }
                Spacer()
                Button("Edit Plan…") { planSheet = .edit(plan) }
                Button("Remove Plan…", role: .destructive) { confirmingRemoval = true }
            }
        }
    }

    private var appsSection: some View {
        Section("Apps Today") {
            ForEach(rows, id: \.app) { row in
                AppRowView(row: row, blockedAt: control.snapshot?.blockedAttempts[row.app], control: control)
            }
        }
    }

    /// Counted apps, apps with a rule, and apps blocked before they sent anything, by name so rows stay put.
    private var rows: [AppSnapshot] {
        guard let snapshot = control.snapshot else { return [] }
        var byApp = Dictionary(snapshot.apps.map { ($0.app, $0) }, uniquingKeysWith: { first, _ in first })
        for app in snapshot.blockedAttempts.keys where byApp[app] == nil {
            byApp[app] = AppSnapshot(app: app, today: .zero, rule: nil, cut: nil)
        }
        return byApp.values.sorted { first, second in
            if (first.app == .other) != (second.app == .other) { return second.app == .other }
            let (one, two) = (AppPresentation.of(first.app), AppPresentation.of(second.app))
            if one.name != two.name { return one.name.localizedStandardCompare(two.name) == .orderedAscending }
            if one.detail != two.detail { return one.detail < two.detail }
            return String(describing: first.app) < String(describing: second.app)
        }
    }
}

/// One app: what it is, today's bytes, its state and its own daily limit.
private struct AppRowView: View {
    let row: AppSnapshot
    let blockedAt: Date?
    let control: FilterControl
    @State private var limitText = ""
    @FocusState private var editingLimit: Bool

    private static let largestLimitMB = 10_000_000

    var body: some View {
        let look = AppPresentation.of(row.app)
        HStack(spacing: 10) {
            Image(nsImage: look.icon).resizable().scaledToFit().frame(width: 24, height: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(look.name)
                Text(detail(look)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Text(bytes(row.today.total)).monospacedDigit().foregroundStyle(.secondary)
            if row.app != .other {
                Picker("State", selection: state) {
                    Text("Unknown").tag(AppState?.none)
                    Divider()
                    Text("Allowed").tag(AppState?.some(.allowed))
                    Text("Essential").tag(AppState?.some(.essential))
                    Text("Blocked").tag(AppState?.some(.blocked))
                }
                .labelsHidden()
                .fixedSize()
                TextField("Daily limit", text: $limitText, prompt: Text("No limit"))
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 88)
                    .focused($editingLimit)
                    .onSubmit { Task { await commitLimit() } }
                Text("MB").foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(look.name)
        .onAppear { limitText = Self.text(savedLimitMB) }
        .onChange(of: savedLimitMB) { _, saved in if !editingLimit { limitText = Self.text(saved) } }
        .onChange(of: editingLimit) { _, editing in if !editing { Task { await commitLimit() } } }
    }

    private var savedLimitMB: Int? { control.rule(for: row.app)?.dailyLimit.map { Int($0 / .megabyte) } }

    /// Unknown drops the rule with its limit, so the field is cleared and can't send that limit back later.
    private var state: Binding<AppState?> {
        Binding(
            get: { control.rule(for: row.app)?.state },
            set: { newState in
                if newState == nil { limitText = Self.text(nil) }
                Task {
                    if newState != nil { await commitLimit() }
                    await control.setState(newState, for: row.app)
                }
            })
    }

    /// Sends only a changed limit. Text that isn't a limit in range goes back to the saved one.
    private func commitLimit() async {
        let text = limitText.trimmingCharacters(in: .whitespaces)
        let typed: Int?
        if text.isEmpty {
            typed = nil
        } else if let megabytes = try? Int(text, format: .number), (1...Self.largestLimitMB).contains(megabytes) {
            typed = megabytes
        } else {
            limitText = Self.text(savedLimitMB)
            return
        }
        guard typed != savedLimitMB else { return }
        await control.setLimit(typed.map { Bytes($0) * .megabyte }, for: row.app)
    }

    private static func text(_ megabytes: Int?) -> String {
        megabytes.map { $0.formatted(.number) } ?? ""
    }

    private func detail(_ look: AppPresentation) -> String {
        if let cut = row.cut { return "\(look.detail), cut: \(cut.label)" }
        if let blockedAt {
            return "\(look.detail), blocked at \(blockedAt.formatted(date: .omitted, time: .shortened))"
        }
        return look.detail
    }
}

private enum PlanSheetMode: Identifiable {
    case mark(NetworkID)
    case edit(Plan)

    var id: String {
        switch self {
        case .mark(let network): "mark \(network.gatewayMAC)"
        case .edit(let plan): plan.id.uuidString
        }
    }
}

/// Marks the network the Mac is on as a data plan, or edits the plan it has.
private struct PlanSheet: View {
    let mode: PlanSheetMode
    let control: FilterControl
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    /// Text bindings, since a number field only updates its value on Return and Save reads what is on screen.
    @State private var gigabytesText: String
    @State private var daysText: String
    @State private var start: Date
    /// Empty leaves Leash's count as it is.
    @State private var usedText = ""
    @State private var saving = false

    init(mode: PlanSheetMode, control: FilterControl) {
        self.mode = mode
        self.control = control
        switch mode {
        case .mark:
            _name = State(initialValue: "Data Plan")
            _gigabytesText = State(initialValue: 30.formatted(.number))
            _daysText = State(initialValue: 30.formatted(.number))
            _start = State(initialValue: Date())
        case .edit(let plan):
            _name = State(initialValue: plan.name)
            _gigabytesText = State(initialValue: (Double(plan.size) / Double(Bytes.gigabyte)).formatted(.number))
            _daysText = State(initialValue: plan.periodDays.formatted(.number))
            _start = State(initialValue: plan.startDay.start(in: .current))
        }
    }

    var body: some View {
        Form {
            Section {
                LabeledContent("Network", value: networkLabel)
                TextField("Name", text: $name)
                LabeledContent("Size") {
                    HStack {
                        TextField("Size", text: $gigabytesText).labelsHidden().frame(width: 72)
                        Text("GB").foregroundStyle(.secondary)
                    }
                }
                LabeledContent("Renews every") {
                    HStack {
                        TextField("Renews every", text: $daysText).labelsHidden().frame(width: 72)
                        Text("days").foregroundStyle(.secondary)
                    }
                }
                DatePicker("Started on", selection: $start, displayedComponents: .date)
                LabeledContent("Used so far") {
                    HStack {
                        TextField("Used so far", text: $usedText, prompt: Text("Leash's count"))
                            .labelsHidden().frame(width: 96)
                        Text("GB").foregroundStyle(.secondary)
                    }
                }
                .disabled(!canSetUsed)
            } header: {
                Text(isNew ? "New Data Plan" : "Edit Data Plan")
            } footer: {
                if isNew {
                    #if DEBUG
                        Text(
                            "Apps without a rule are blocked on this network. DNS, certificate checks, push, time, Leash and Claude Code keep working."
                        )
                    #else
                        Text(
                            "New apps are blocked on this network until you allow them. DNS, certificate checks, push and time keep working."
                        )
                    #endif
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button(isNew ? "Mark as Plan" : "Save", action: save).disabled(!valid || saving)
            }
        }
    }

    private var isNew: Bool {
        if case .mark = mode { return true }
        return false
    }

    private var networkLabel: String {
        let network: NetworkID? =
            switch mode {
            case .mark(let network): network
            case .edit(let plan): plan.networks.first
            }
        return network.map { "\($0.interfaceType.label), \($0.gatewayMAC)" } ?? "None"
    }

    private var size: Bytes? {
        let text = gigabytesText.trimmingCharacters(in: .whitespaces)
        guard let gigabytes = try? Double(text, format: .number), gigabytes > 0, gigabytes <= 1_000_000 else {
            return nil
        }
        return Bytes((gigabytes * Double(Bytes.gigabyte)).rounded())
    }

    private var periodDays: Int? {
        let text = daysText.trimmingCharacters(in: .whitespaces)
        guard let days = try? Int(text, format: .number), (1...366).contains(days) else { return nil }
        return days
    }

    /// Leash knows the count only for the plan this Mac is on, and a new plan starts from zero.
    private var canSetUsed: Bool {
        switch mode {
        case .mark: true
        case .edit(let plan): control.snapshot?.planID == plan.id
        }
    }

    /// Nil when the field is empty. Invalid text also reads as nil, and `valid` refuses it.
    private var used: Bytes? {
        let text = usedText.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty, let gigabytes = try? Double(text, format: .number), gigabytes >= 0,
            gigabytes <= 1_000_000
        else { return nil }
        return Bytes((gigabytes * Double(Bytes.gigabyte)).rounded())
    }

    private var valid: Bool {
        // A field the network change disabled no longer counts, since Save leaves its value out.
        let usedIsValid = !canSetUsed || usedText.trimmingCharacters(in: .whitespaces).isEmpty || used != nil
        return !name.trimmingCharacters(in: .whitespaces).isEmpty && size != nil && periodDays != nil && usedIsValid
    }

    private func save() {
        guard let size, let periodDays else { return }
        saving = true
        let startDay = CalendarDay(start, calendar: .current)
        let used = canSetUsed ? used : nil
        Task {
            switch mode {
            case .mark(let network):
                await control.markPlan(
                    network, name: name, size: size, periodDays: periodDays, startDay: startDay, usedSoFar: used)
            case .edit(let plan):
                await control.editPlan(
                    plan, name: name, size: size, periodDays: periodDays, startDay: startDay, usedSoFar: used)
            }
            dismiss()
        }
    }
}

private func bytes(_ count: Bytes) -> String {
    count.formatted(.byteCount(style: .decimal))
}

extension InterfaceType {
    fileprivate var label: String {
        switch self {
        case .wifi: "Wi-Fi"
        case .wired: "Ethernet"
        case .cellular: "Cellular"
        case .other: "Other"
        }
    }
}

extension DropReason {
    fileprivate var label: String {
        switch self {
        case .unknown: "unknown app"
        case .blocked: "blocked"
        case .appLimit: "over its limit"
        case .allowance: "over today's allowance"
        }
    }
}
