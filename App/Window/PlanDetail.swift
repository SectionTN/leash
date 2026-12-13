import LeashCore
import SwiftUI

/// One plan in the window: its numbers, the filter over its apps, the apps, and the toolbar that acts on the plan.
struct PlanDetail: View {
    let control: FilterControl
    let plan: Plan
    @Binding var filter: AppFilter
    @Binding var search: String
    let edit: () -> Void
    @FocusState private var searching: Bool

    private var wording: Wording { .current }
    /// What one click on the Add button adds for today.
    private var addAmount: Bytes { AddDataAmount.current }
    /// Today's use, stops and attempts are known only for the plan the Mac is on, while Leash responds.
    private var isCurrent: Bool { control.currentPlanID == plan.id }

    var body: some View {
        let apps = PlanApps(
            plan: plan, configuration: control.configuration,
            snapshot: control.reachable == true ? control.snapshot : nil, now: control.now, calendar: .leash)
        let digest = isCurrent ? control.lastDigest : nil
        VStack(alignment: .leading, spacing: 0) {
            PeriodReader(control: control, plan: plan) { reading in
                NumbersStrip(
                    digest: digest, plan: plan, reading: reading,
                    renewal: wording.renewalFigure(plan, on: control.now), note: note)
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, 14)
            if let note = digest?.newAppsLine {
                Text(note).font(.callout).foregroundStyle(.secondary)
                    .padding(.horizontal, 18).padding(.bottom, 8)
            }
            ViewThatFits(in: .horizontal) {
                filters(apps).pickerStyle(.segmented).labelsHidden().fixedSize()
                filters(apps).pickerStyle(.menu).fixedSize()
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 10)
            if control.reachable == nil {
                LoadingApps()
            } else {
                AppsTable(
                    control: control, plan: plan, apps: apps, filter: filter, search: search,
                    over: digest?.isOver ?? false, isCurrent: isCurrent, focusSearch: { searching = true })
            }
        }
        .navigationTitle(plan.name)
        .navigationSubtitle(wording.planSummary(plan))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(wording.addData(addAmount)) { Task { await control.addTopUp(plan: plan.id) } }
                    .disabled(!isCurrent)
            }
            ToolbarItem(placement: .primaryAction) {
                Button("Edit Data Plan…") { edit() }
            }
        }
        .searchable(text: $search, placement: .toolbar, prompt: "Search apps")
        .searchFocused($searching)
    }

    private func filters(_ apps: PlanApps) -> some View {
        Picker("Show", selection: $filter) {
            ForEach(AppFilter.allCases, id: \.self) { Text(apps.title(of: $0)).tag($0) }
        }
    }

    /// Said only while Leash responds. Any other state has its banner above.
    private var note: String? {
        guard control.reachable == true, !isCurrent else { return nil }
        return "Today's use shows when your Mac is on this data plan's network."
    }
}

/// Stands in for the apps until Leash first answers. It waits 300 ms, so a quick answer never flashes it.
private struct LoadingApps: View {
    @State private var shown = false

    var body: some View {
        Group {
            if shown {
                ContentUnavailableView {
                    Label {
                        Text("Loading apps…")
                    } icon: {
                        ProgressView()
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task {
            try? await Task.sleep(for: .milliseconds(300))
            shown = true
        }
    }
}
