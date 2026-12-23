import LeashCore
import SwiftUI

struct HistoryView: View {
    let control: FilterControl
    let sidebarPlan: UUID?
    let measures: WindowMeasures
    @State private var selection = PlanSelection()

    var body: some View {
        let plans = control.configuration.plans
        let current = control.currentPlanID ?? sidebarPlan
        let shown = selection.resolved(plans: plans, current: current)
        if let plan = plans.first(where: { $0.id == shown }) {
            HistoryTimeline(control: control, plan: plan, measures: measures)
                .id(PeriodSchedule(id: plan.id, start: plan.startDay, days: plan.periodDays))
                // With more than one plan, the picker names the plan.
                .navigationSubtitle(plans.count > 1 ? "" : plan.name)
                .toolbar {
                    if plans.count > 1 {
                        ToolbarItem {
                            Picker(
                                "Data plan",
                                selection: Binding(
                                    get: { plan.id },
                                    set: { selection.pick($0, current: current) })
                            ) {
                                ForEach(plans) { Text($0.name).tag($0.id) }
                            }
                            .labelsHidden()
                            // A longer name would push the other buttons out of a narrow toolbar.
                            .frame(maxWidth: 180)
                            .inToolbarOverScene()
                        }
                    }
                }
                .onChange(of: shown, initial: true) { _, _ in selection.settle(plans: plans, current: current) }
                .onChange(of: current) { _, _ in selection.settle(plans: plans, current: current) }
        }
    }

    private struct PeriodSchedule: Hashable {
        let id: UUID
        let start: CalendarDay
        let days: Int
    }
}
