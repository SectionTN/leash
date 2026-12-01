import Foundation

/// One plan's usage as the engine needs it: Leash's count for the period before today, and today per app.
public struct PlanDay: Equatable, Sendable {
    public let plan: Plan
    /// Leash's own count from the period's first day to today's start.
    public let countedBeforeToday: Bytes
    public private(set) var today: TodayUsage

    public init(plan: Plan, day: CalendarDay, countedBeforeToday: Bytes, todayPerApp: [AppKey: UsageTotals]) {
        self.plan = plan
        self.countedBeforeToday = max(0, countedBeforeToday)
        today = TodayUsage(day: day, perApp: todayPerApp)
    }

    /// True while `date` falls on this day. A later day needs a new value from the archive.
    public func holds(_ date: Date, calendar: Calendar) -> Bool {
        CalendarDay(date, calendar: calendar) == today.day
    }

    /// The day that holds `date`, worked out in memory for when the store can't be read.
    public func moved(to date: Date, calendar: Calendar) -> PlanDay {
        guard !holds(date, calendar: calendar) else { return self }
        let samePeriod =
            plan.periodStartDay(containing: date, calendar: calendar)
            == plan.periodStartDay(containing: today.day.start(in: calendar), calendar: calendar)
        return PlanDay(
            plan: plan, day: CalendarDay(date, calendar: calendar),
            countedBeforeToday: samePeriod ? countedBeforeToday.saturatingAdd(today.total.total) : 0, todayPerApp: [:])
    }

    /// The day worked out in memory while the store can't be read: the last known day of this plan, plus the new bytes.
    public static func estimate(
        for plan: Plan, from current: PlanDay?, at date: Date, adding drained: [AppKey: UsageTotals],
        calendar: Calendar
    ) -> PlanDay {
        var estimate: PlanDay
        if let current, current.plan.id == plan.id {
            estimate = PlanDay(
                plan: plan, day: current.today.day, countedBeforeToday: current.countedBeforeToday,
                todayPerApp: current.today.perApp
            )
            .moved(to: date, calendar: calendar)
        } else {
            estimate = PlanDay(
                plan: plan, day: CalendarDay(date, calendar: calendar), countedBeforeToday: 0, todayPerApp: [:])
        }
        estimate.add(drained, at: date, calendar: calendar)
        return estimate
    }

    public mutating func add(_ drained: [AppKey: UsageTotals], at date: Date, calendar: Calendar) {
        today.add(drained, at: date, calendar: calendar)
    }

    /// Used before today, with the plan's correction when it belongs to this period. Never below zero.
    public func usedBeforeToday(calendar: Calendar) -> Bytes {
        let start = plan.periodStartDay(containing: today.day.start(in: calendar), calendar: calendar)
        let correction = plan.correction.flatMap { $0.periodStart == start ? $0.bytes : nil } ?? 0
        return max(0, countedBeforeToday.saturatingAdd(correction))
    }

    public func periodSnapshot(calendar: Calendar) -> PeriodSnapshot {
        let date = today.day.start(in: calendar)
        let period = plan.period(containing: date, calendar: calendar)
        return PeriodSnapshot(
            start: CalendarDay(period.start, calendar: calendar), end: CalendarDay(period.end, calendar: calendar),
            daysLeft: plan.daysLeft(on: date, calendar: calendar), countedBeforeToday: countedBeforeToday,
            usedBeforeToday: usedBeforeToday(calendar: calendar))
    }

    /// Today's allowance plus the day's top-ups.
    public func todayLimit(topUps: [TopUp], calendar: Calendar) -> Bytes {
        plan.dailyAllowance(
            usedBeforeToday: usedBeforeToday(calendar: calendar), on: today.day.start(in: calendar), calendar: calendar
        )
        .saturatingAdd(dayTopUp(topUps, planID: plan.id, day: today.day))
    }
}
