import Foundation

/// Works a period's history out again only when its data or the day changes, not with every second of an open window.
@MainActor
public final class PlanHistoryCache {
    private struct Source: Equatable {
        let plan: Plan
        let period: PlanPeriod
        let hours: UsageHistory
        /// Nil while the Mac isn't on the plan.
        let live: Live?
        let today: CalendarDay
        let calendar: Calendar
    }

    /// The part of a snapshot a history shows.
    private struct Live: Equatable {
        let today: UsageTotals
        let period: PeriodSnapshot?
    }

    private var last: (source: Source, history: PlanHistory)?
    private(set) var built = 0

    public init() {}

    public func history(
        plan: Plan, period: PlanPeriod, hours: UsageHistory, snapshot: FilterSnapshot?, now: Date, calendar: Calendar
    ) -> PlanHistory {
        let live = snapshot.flatMap { $0.planID == plan.id ? Live(today: $0.todayTotal, period: $0.period) : nil }
        let source = Source(
            plan: plan, period: period, hours: hours, live: live, today: CalendarDay(now, calendar: calendar),
            calendar: calendar)
        if let last, last.source == source { return last.history }
        let history = PlanHistory(
            plan: plan, period: period, history: hours, snapshot: snapshot, now: now, calendar: calendar)
        last = (source, history)
        built += 1
        return history
    }
}
