import LeashCore
import SwiftUI

/// One row of the apps table: an app of the plan, or the row that holds what macOS itself needs.
struct AppRowItem: Identifiable {
    enum ID: Hashable {
        case app(AppKey)
        /// The row the Apple basics and Other data sit under.
        case macOS
    }

    let id: ID
    /// Nil for the macOS row, which is a sum and not an app.
    let line: AppLine?
    let name: String
    let detail: String
    let icon: NSImage
    let today: Bytes
    /// The user can give the app a state and a limit. What macOS needs and Leash itself take neither.
    let editable: Bool

    @MainActor static func app(_ line: AppLine, editable: Bool) -> AppRowItem {
        let look = AppPresentation.of(line.app)
        return AppRowItem(
            id: .app(line.app), line: line, name: look.name, detail: look.detail, icon: look.icon, today: line.today,
            editable: editable)
    }

    @MainActor static func macOS(_ system: [AppLine]) -> AppRowItem {
        AppRowItem(
            id: .macOS, line: nil, name: "macOS", detail: "System and other",
            icon: NSImage(named: NSImage.computerName) ?? NSImage(),
            today: system.reduce(0) { $0.saturatingAdd($1.today) }, editable: false)
    }
}

/// A column's place in the sort order. The table reads the column and the direction from it, and LeashCore sorts.
struct AppComparator: SortComparator, Hashable {
    let key: AppSortKey
    var order: SortOrder = .forward

    func compare(_ lhs: AppRowItem, _ rhs: AppRowItem) -> ComparisonResult {
        guard let first = lhs.line, let second = rhs.line, first.app != second.app else { return .orderedSame }
        let names = [first.app: lhs.name, second.app: rhs.name]
        let leading = sorted([first, second], by: key, ascending: order == .forward, name: { names[$0] ?? "" }).first
        return leading?.app == first.app ? .orderedAscending : .orderedDescending
    }
}

/// The plan's apps in a sortable table. Rows keep their places while the pointer is over it or a row is in use.
struct AppsTable: View {
    static let minimumWidth: CGFloat = 550
    private static let widthWithStatus: CGFloat = 720
    private enum Columns { case rules, compact, full }

    let control: FilterControl
    let plan: Plan
    let apps: PlanApps
    let filter: AppFilter
    let search: String
    /// Today's data is used up on this plan, so Always Allowed apps say they still work.
    let over: Bool
    /// The Mac is on this plan, so today's data can be added to an app's own limit.
    let isCurrent: Bool
    let focusSearch: () -> Void

    @State private var selection: Set<AppRowItem.ID> = []
    @State private var usageOrder = [AppComparator(key: .today, order: .reverse)]
    @State private var rulesOrder = [AppComparator(key: .name)]
    @State private var held = HeldOrder()
    @State private var menuOpen = false
    @State private var pointerInside = false
    @State private var editingLimit: LimitEdit?
    @State private var measuredColumns = Columns.compact
    @State private var limitRequest: LimitRequest?
    @AppStorage("macOSRowExpanded") private var expanded = false

    private var wording: Wording { .current }
    private var searchText: String { search.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        let lines = orderedLines
        let system = apps.shownSystem(filter, search: search, name: { name($0) }, developer: { developer($0) })
        let chosen = editable(selection, among: lines)
        VStack(alignment: .leading, spacing: 0) {
            if apps.lines.isEmpty, filter == .all, searchText.isEmpty {
                noAppsYet
            } else {
                GeometryReader { bounds in
                    let compact = bounds.size.width < Self.widthWithStatus
                    let columns: Columns = apps.today == nil ? .rules : compact ? .compact : .full
                    table(lines, system: system, chosen: chosen, compact: compact)
                        .id(measuredColumns)
                        // Rebuild for new columns only after the user finishes typing a limit.
                        .onChange(of: editingLimit == nil ? columns : nil, initial: true) { _, next in
                            if let next { measuredColumns = next }
                        }
                }
                Divider()
                Text(apps.footer(wording, counting: control.snapshot?.counting))
                    .accessibilityLabel(apps.footer(wording.forVoiceOver, counting: control.snapshot?.counting))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .padding(.horizontal, 18)
                    .padding(.vertical, 8)
            }
        }
        .sheet(item: $limitRequest) { request in
            LimitEditor(
                appName: title(of: request.apps), icon: icon(of: request.apps), planName: plan.name,
                limit: sharedLimit(of: request.apps), showsCancel: true
            ) { limit in
                limitRequest = nil
                setLimit(limit, for: request.apps, plan: request.plan)
            }
        }
        .focusedSceneValue(\.appsSelection, commands(for: chosen))
        .onReceive(NotificationCenter.default.publisher(for: NSMenu.didBeginTrackingNotification)) { _ in
            menuOpen = true
        }
        .onReceive(NotificationCenter.default.publisher(for: NSMenu.didEndTrackingNotification)) { _ in
            menuOpen = false
        }
        .onChange(of: HeldOrder(basis: basis, order: lines.map(\.app)), initial: true) { _, shown in held = shown }
        // What was selected, typed or asked belongs to the plan that was on screen.
        .onChange(of: plan.id) {
            selection = []
            editingLimit = nil
            limitRequest = nil
        }
    }

    private func table(_ lines: [AppLine], system: [AppLine], chosen: Set<AppKey>, compact: Bool) -> some View {
        Table(of: AppRowItem.self, selection: $selection, sortOrder: sortOrder) {
            columns(compact: compact)
        } rows: {
            ForEach(lines.map { AppRowItem.app($0, editable: $0.app != control.leash) }) { TableRow($0) }
            // An empty group has no row, so a search or a filter that keeps none of it hides it.
            ForEach(system.isEmpty ? [] : [AppRowItem.macOS(apps.system)]) { group in
                DisclosureTableRow(group, isExpanded: expansion) {
                    ForEach(system.map { AppRowItem.app($0, editable: false) }) { TableRow($0) }
                }
            }
        }
        .onHover { inside in pointerInside = inside }
        .contextMenu(forSelectionType: AppRowItem.ID.self) { rows in
            let targets = editable(rows, among: lines)
            if !targets.isEmpty { AppsMenuItems(selection: commands(for: targets), shortcuts: false) }
        } primaryAction: { rows in
            editLimit(of: editable(rows, among: lines))
        }
        .onKeyPress(.return) {
            editLimit(of: chosen) ? .handled : .ignored
        }
        .overlay {
            if lines.isEmpty, system.isEmpty, !searchText.isEmpty {
                ContentUnavailableView.search(text: searchText).allowsHitTesting(false)
            }
        }
    }

    /// Stands in for the table, the macOS row included, until an app uses data on the plan or tries to.
    private var noAppsYet: some View {
        ContentUnavailableView {
            Label("No apps yet today", systemImage: "app.dashed")
        } description: {
            Text("Apps appear here when they use data on this data plan, or try to.")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Columns

    /// The ideal widths fit the narrowest table with these columns, since a table never shrinks them once it shows.
    @TableColumnBuilder<AppRowItem, AppComparator>
    private func columns(compact: Bool) -> some TableColumnContent<AppRowItem, AppComparator> {
        TableColumn("App", sortUsing: AppComparator(key: .name)) { item in appCell(item, compact: compact) }
            .width(min: 150, ideal: compact ? 150 : 170)
        TableColumn("State", sortUsing: AppComparator(key: .state)) { item in stateCell(item) }
            .width(min: 132, ideal: 132, max: 190)
        TableColumn("Daily limit", sortUsing: AppComparator(key: .limit)) { item in limitCell(item) }
            .width(min: 98, ideal: 98, max: 140)
        // The first click on Today or Status puts the most first.
        if apps.today != nil {
            TableColumn("Today", sortUsing: AppComparator(key: .today, order: .reverse)) { item in todayCell(item) }
                .width(min: 60, ideal: compact ? 60 : 80, max: 120)
                .alignment(.trailing)
            if !compact {
                TableColumn("Status", sortUsing: AppComparator(key: .status, order: .reverse)) { item in
                    statusCell(item)
                }
                .width(min: 146, ideal: 146)
            }
        }
    }

    /// The first cell speaks for the whole row: the app, today's use, its state and what happened to it.
    private func appCell(_ item: AppRowItem, compact: Bool) -> some View {
        HStack(spacing: 7) {
            // The images macOS gives have an empty margin, so this one looks 26 points wide.
            Image(nsImage: item.icon).resizable().frame(width: 32, height: 32)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.name).fontWeight(.semibold).lineLimit(1).help(item.name)
                let status = compact ? item.line?.status(over: over, wording: wording, compact: true) : nil
                Text(status ?? item.detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .allowsTightening(true)
                    .help(compact ? item.line?.status(over: over, wording: wording) ?? item.detail : item.detail)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(rowLabel(item))
    }

    @ViewBuilder
    private func stateCell(_ item: AppRowItem) -> some View {
        if let line = item.line {
            if item.editable {
                StateMenu(
                    line: line, newApps: control.policy(for: plan.id),
                    onChange: { state in setState(state, for: [line.app]) },
                    onLimit: { askLimit(for: [line.app]) },
                    onTopUp: isCurrent ? { addData(to: line.app) } : nil
                )
                .accessibilityLabel(line.stateAccessibilityLabel(name: item.name))
            } else if line.app != .other, let state = line.rule?.state {
                // What macOS needs and Leash itself show their state and offer no way to change it.
                Label(state.title, systemImage: StateMenu.symbol(of: state))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .accessibilityHint(line.app == control.leash ? "\(StateMenu.leashNote)." : "")
            }
        }
    }

    @ViewBuilder
    private func limitCell(_ item: AppRowItem) -> some View {
        if let line = item.line, item.editable {
            let edit = LimitEdit(app: line.app, plan: plan.id)
            LimitCell(
                limit: line.rule?.dailyLimit,
                editing: Binding(
                    get: { editingLimit == edit },
                    // Ending one row's edit never ends the edit another row has just begun.
                    set: { editing in
                        if editing { editingLimit = edit } else if editingLimit == edit { editingLimit = nil }
                    }),
                commit: { limit in
                    // The plan the typing began on, even when the sidebar has just moved to another one.
                    guard let typed = editingLimit, typed.app == line.app else { return }
                    setLimit(limit, for: [typed.app], plan: typed.plan)
                })
        }
    }

    private func todayCell(_ item: AppRowItem) -> some View {
        RowFigure(bytes: item.today)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(wording.forVoiceOver.bytes(item.today)) today")
    }

    @ViewBuilder
    private func statusCell(_ item: AppRowItem) -> some View {
        if let line = item.line, let status = line.status(over: over, wording: wording) {
            Text(status)
                .font(.callout)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .help(status)
                .accessibilityLabel(line.status(over: over, wording: wording.forVoiceOver) ?? status)
        }
    }

    /// Today's use is read only where it is counted.
    private func rowLabel(_ item: AppRowItem) -> String {
        let counted = apps.today != nil
        if let line = item.line {
            return counted
                ? line.accessibilityLabel(name: item.name, over: over, wording: wording)
                : line.ruleAccessibilityLabel(name: item.name)
        }
        let use = counted ? ", \(wording.forVoiceOver.bytes(item.today)) today" : ""
        return "\(item.name)\(use). \(item.detail)."
    }

    // MARK: Order

    private var sortOrder: Binding<[AppComparator]> { apps.today == nil ? $rulesOrder : $usageOrder }

    private var sort: AppComparator { sortOrder.wrappedValue.first ?? AppComparator(key: .name) }

    private var basis: OrderBasis {
        OrderBasis(plan: plan.id, filter: filter, search: search, usage: usageOrder.first, rules: rulesOrder.first)
    }

    /// The pointer, an open menu, a limit being typed and the limit sheet all point at a row, so rows stay put.
    private var holding: Bool { pointerInside || menuOpen || editingLimit != nil || limitRequest != nil }

    /// Sorted for the column in use. While held, each row keeps its place and only its figures change.
    private var orderedLines: [AppLine] {
        let shown = apps.shown(filter, search: search, name: { name($0) }, developer: { developer($0) })
        let fresh = sorted(shown, by: sort.key, ascending: sort.order == .forward, name: { name($0) })
        return holding && held.basis == basis ? keepingOrder(held.order, fresh) : fresh
    }

    /// The search opens the macOS row, so a match inside it is never hidden.
    private var expansion: Binding<Bool> {
        Binding(get: { expanded || !searchText.isEmpty }, set: { open in expanded = open })
    }

    private func name(_ app: AppKey) -> String { AppPresentation.of(app).name }

    private func developer(_ app: AppKey) -> String? { AppPresentation.of(app).developer }

    // MARK: Edits

    /// The apps among these rows that are on screen and take a state.
    private func editable(_ rows: Set<AppRowItem.ID>, among lines: [AppLine]) -> Set<AppKey> {
        Set(lines.map(\.app).filter { rows.contains(.app($0)) && $0 != control.leash })
    }

    private func commands(for targets: Set<AppKey>) -> AppsSelection {
        AppsSelection(
            apps: targets, plan: plan.id, control: control, askLimit: { askLimit(for: targets) }, search: focusSearch)
    }

    private func setState(_ state: AppState?, for targets: Set<AppKey>) {
        Task { await control.setState(state, for: targets, plan: plan.id) }
    }

    /// No Limit only touches apps that have one, so it never turns a new app into an allowed one.
    private func setLimit(_ limit: Bytes?, for targets: Set<AppKey>, plan planID: UUID) {
        let limited = Set(apps.lines.filter { $0.rule?.dailyLimit != nil }.map(\.app))
        let changed = limit == nil ? targets.intersection(limited) : targets
        guard !changed.isEmpty else { return }
        Task { await control.setLimit(limit, for: changed, plan: planID) }
    }

    private func addData(to app: AppKey) {
        Task { await control.addTopUp(plan: plan.id, app: app) }
    }

    private func askLimit(for targets: Set<AppKey>) {
        guard !targets.isEmpty, limitRequest == nil else { return }
        limitRequest = LimitRequest(apps: targets, plan: plan.id)
    }

    /// Double-click and Return type a limit in the row itself, for one app at a time.
    @discardableResult
    private func editLimit(of targets: Set<AppKey>) -> Bool {
        guard targets.count == 1, let app = targets.first else { return false }
        let edit = LimitEdit(app: app, plan: plan.id)
        guard editingLimit != edit else { return false }
        editingLimit = edit
        return true
    }

    private func icon(of targets: Set<AppKey>) -> NSImage? {
        targets.count == 1 ? targets.first.map { AppPresentation.of($0).icon } : nil
    }

    private func title(of targets: Set<AppKey>) -> String {
        if targets.count == 1, let app = targets.first { return name(app) }
        return "\(targets.count) apps"
    }

    /// The limit the apps share, to start the field from. Nil when they differ or have none.
    private func sharedLimit(of targets: Set<AppKey>) -> Bytes? {
        let limits = Set(apps.lines.filter { targets.contains($0.app) }.map { $0.rule?.dailyLimit })
        return limits.count == 1 ? limits.first ?? nil : nil
    }
}

/// What the rows on screen were sorted for, so a new sort, filter, search or plan is never held back.
private struct OrderBasis: Equatable {
    let plan: UUID
    let filter: AppFilter
    let search: String
    // Losing the connection changes which sort applies without changing the user's choices.
    let usage: AppComparator?
    let rules: AppComparator?
}

/// The order on screen and what it was sorted for.
private struct HeldOrder: Equatable {
    var basis: OrderBasis?
    var order: [AppKey] = []
}

/// A limit being typed in a row, on the plan that was on screen when typing began.
private struct LimitEdit: Equatable {
    let app: AppKey
    let plan: UUID
}

/// One daily limit asked for one app or several, on the plan that was on screen when it was asked.
private struct LimitRequest: Identifiable {
    let apps: Set<AppKey>
    let plan: UUID
    let id = UUID()
}
