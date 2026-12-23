import LeashCore
import SwiftUI

/// The main window: the data plans in a sidebar, and the picked plan's numbers and apps beside it.
struct MainView: View {
    let control: FilterControl
    @State private var selection = PlanSelection()
    #if DEBUG
        @State private var showsHistory = Demo.screen == .history || Demo.screen == .hours
    #else
        @State private var showsHistory = false
    #endif
    @State private var filter = AppFilter.all
    @State private var search = ""
    @State private var sheet: WindowSheet?

    private var plans: [Plan] { control.configuration.plans }

    var body: some View {
        let current = control.currentPlanID
        // Worked out on every pass, so a plan removed a moment ago never leaves the detail blank.
        let shown = selection.resolved(plans: plans, current: current)
        let offer = AddPlanOffer(
            status: control.status, snapshot: control.reachable == true ? control.snapshot : nil, plans: plans)
        NavigationSplitView {
            PlanSidebar(
                control: control, selection: showsHistory ? .history : shown.map { .plan($0) }, offer: offer,
                select: { select($0) }, add: { add(offer) }
            )
            .navigationSplitViewColumnWidth(min: 190, ideal: 210, max: 300)
        } detail: {
            // The page's own minimum is the window's, whatever its words ask for.
            GeometryReader { window in
                if showsHistory, !plans.isEmpty {
                    VStack(spacing: 0) {
                        WindowWarnings(control: control)
                        StateBanner(control: control)
                        HistoryView(control: control, sidebarPlan: shown)
                    }
                } else {
                    let plan = plans.first { $0.id == shown }
                    VStack(spacing: 0) {
                        PlanHero(
                            control: control, plan: plan,
                            measures: .plan(height: window.size.height + window.safeAreaInsets.top))
                        WindowWarnings(control: control)
                        if let plan {
                            PlanDetail(control: control, plan: plan, filter: $filter, search: $search) {
                                sheet = .edit(plan.id)
                            }
                        } else {
                            noPlans(offer)
                        }
                    }
                    .ignoresSafeArea(.container, edges: .top)
                }
            }
            .sceneUnderToolbar(!showsHistory)
            .frame(minWidth: AppsTable.minimumWidth)
            .navigationSplitViewColumnWidth(min: AppsTable.minimumWidth, ideal: AppsTable.minimumWidth)
        }
        // The toolbar adds 52 points, so the window is at least 760 by 520.
        .frame(minWidth: 760, minHeight: 468)
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .edit(let plan): EditPlanSheet(control: control, plan: plan)
            case .add(let network): AddPlanSheet(control: control, expected: network)
            }
        }
        .onChange(of: Following(plans: plans.map(\.id), current: current), initial: true) { _, now in
            selection.settle(plans: plans, current: now.current)
            if now.plans.isEmpty { showsHistory = false }
            // A plan removed while its sheet is open takes the sheet with it.
            if case .edit(let plan) = sheet, !now.plans.contains(plan) { sheet = nil }
        }
        .onChange(of: MainRouter.shared.pending, initial: true) { _, route in
            if let route { open(route) }
        }
        .onChange(of: control.reachable != nil) { _, answered in
            if answered, let route = MainRouter.shared.pending { open(route) }
        }
        .onAppear { control.surface(.main, visible: true) }
        .onDisappear { control.surface(.main, visible: false) }
    }

    private func add(_ offer: AddPlanOffer) {
        if case .offered(let network) = offer { sheet = .add(network) }
    }

    private func noPlans(_ offer: AddPlanOffer) -> some View {
        ContentUnavailableView {
            Label("No data plans yet", systemImage: "simcard")
        } description: {
            Text("Join the network that has the data limit, then add its data plan.")
        } actions: {
            Button("Add Data Plan…") { add(offer) }
                .buttonStyle(.borderedProminent)
                .disabled(!offer.isOffered)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle("Leash")
    }

    private func select(_ item: SidebarItem?) {
        switch item {
        case .history: showsHistory = true
        case .plan(let plan): pick(plan)
        case nil: pick(nil)
        }
    }

    private func pick(_ plan: UUID?) {
        showsHistory = false
        selection.pick(plan, current: control.currentPlanID)
        selection.settle(plans: plans, current: control.currentPlanID)
    }

    /// Takes a route from the popover or from setup: its plan, its filter with the search cleared, and the edit sheet.
    private func open(_ route: MainRoute) {
        guard
            let target = RouteTarget.resolve(
                plan: route.plan, editing: route.editing, plans: plans, answered: control.reachable != nil,
                current: control.currentPlanID)
        else { return }
        MainRouter.shared.pending = nil
        pick(target.pick)
        filter = route.filter
        search = ""
        if let network = route.adding {
            sheet = .add(network)
        } else if let plan = target.edit {
            sheet = .edit(plan)
        }
    }

    /// What decides the plan shown when the user picked none.
    private struct Following: Equatable {
        let plans: [UUID]
        let current: UUID?
    }
}

/// The sheets the main window presents.
enum WindowSheet: Hashable, Identifiable {
    case edit(UUID)
    case add(NetworkID)

    var id: Self { self }
}
