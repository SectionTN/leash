import Foundation

/// A nil anchor follows renewals. Opening a day changes the query, since app totals cover the entire requested range.
public struct HistoryPosition: Equatable, Sendable {
    public enum Direction: Sendable { case earlier, later }

    private var anchor: CalendarDay?
    public private(set) var highlighted: CalendarDay?
    public private(set) var openDay: CalendarDay?
    /// The pointer chose or opened the highlighted day, so it goes when the pointer leaves the chart.
    private var isPointed = false

    public init() {}

    public func period(plan: Plan, now: Date, calendar: Calendar) -> PlanPeriod {
        plan.period(containing: anchor?.start(in: calendar) ?? now, calendar: calendar)
    }

    public func request(plan: Plan, now: Date, calendar: Calendar) -> HistoryRequest {
        if let openDay, let day = calendar.dateInterval(of: .day, for: openDay.start(in: calendar)) {
            return HistoryRequest(planID: plan.id, from: day.start, to: day.end)
        }
        let range = period(plan: plan, now: now, calendar: calendar)
        if range.start > now, let today = calendar.dateInterval(of: .day, for: now) {
            return HistoryRequest(planID: plan.id, from: today.start, to: today.end)
        }
        return HistoryRequest(planID: plan.id, from: range.start, to: range.end)
    }

    public mutating func previous(plan: Plan, now: Date, calendar: Calendar) {
        let shown = period(plan: plan, now: now, calendar: calendar)
        guard let previous = plan.period(before: shown, calendar: calendar) else { return }
        self = HistoryPosition()
        anchor = CalendarDay(previous.start, calendar: calendar)
    }

    public mutating func next(plan: Plan, now: Date, calendar: Calendar) {
        let shown = period(plan: plan, now: now, calendar: calendar)
        let current = plan.period(containing: now, calendar: calendar)
        self = HistoryPosition()
        if shown.end < current.start { anchor = CalendarDay(shown.end, calendar: calendar) }
    }

    /// Highlights the day under the pointer without opening it. Nil, or a day outside `days`, is the whole period.
    public mutating func point(at day: CalendarDay?, in days: [DayUsage]) {
        highlighted = days.first { $0.day == day }?.day
        isPointed = highlighted != nil
    }

    /// Only a day of the pointer goes with it. The keyboard's stays.
    public mutating func pointerLeft() {
        if isPointed { point(at: nil, in: []) }
    }

    public mutating func move(_ direction: Direction, in days: [DayUsage]) {
        isPointed = false
        guard let index = days.firstIndex(where: { $0.day == highlighted }) else {
            highlighted = days.last?.day
            return
        }
        let next = index + (direction == .earlier ? -1 : 1)
        if days.indices.contains(next) { highlighted = days[next].day }
    }

    public mutating func open(_ day: CalendarDay, in days: [DayUsage], byPointer: Bool) {
        guard days.contains(where: { $0.day == day }) else { return }
        isPointed = byPointer
        highlighted = day
        openDay = day
    }

    public mutating func close() {
        openDay = nil
        pointerLeft()
    }
}
