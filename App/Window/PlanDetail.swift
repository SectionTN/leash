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
    private var addAmount: Bytes { .defaultTopUp }
    /// Today's use, stops and attempts are known only for the plan the Mac is on, while Leash responds.
    private var isCurrent: Bool { control.currentPlanID == plan.id }

    var body: some View {
        let apps = PlanApps(
            plan: plan, configuration: control.configuration,
            snapshot: control.reachable == true ? control.snapshot : nil, now: control.now, calendar: .leash)
        VStack(alignment: .leading, spacing: 0) {
            NumbersStrip(
                digest: isCurrent ? control.lastDigest : nil, renewal: wording.renewalFigure(plan, on: control.now),
                note: note
            )
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, 14)
            Picker("Show", selection: $filter) {
                ForEach(AppFilter.allCases, id: \.self) { Text(apps.title(of: $0)).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .padding(.horizontal, 18)
            .padding(.bottom, 10)
            List(shown(apps)) { line in
                LabeledContent(AppPresentation.of(line.app).name, value: wording.bytes(line.today))
            }
            Divider()
            Text(apps.footer(wording, counting: control.snapshot?.counting))
                .font(.callout)
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
        }
        .navigationTitle(plan.name)
        .navigationSubtitle(wording.planSummary(plan))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(wording.addData(addAmount)) { Task { await control.addTopUp(plan: plan.id) } }
                    .disabled(!isCurrent)
            }
            ToolbarItem(placement: .primaryAction) {
                Button("Edit Data Plan…", action: edit)
            }
        }
        .searchable(text: $search, placement: .toolbar, prompt: "Search apps")
        .searchFocused($searching)
    }

    /// Said only while Leash responds. Any other state has its banner above.
    private var note: String? {
        guard control.reachable == true, !isCurrent else { return nil }
        return "Today's use shows when your Mac is on this data plan's network."
    }

    private func shown(_ apps: PlanApps) -> [AppLine] {
        apps.shown(
            filter, search: search, name: { AppPresentation.of($0).name },
            developer: { AppPresentation.of($0).developer })
    }
}
