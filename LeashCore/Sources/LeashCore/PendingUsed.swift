import Foundation

/// A carrier figure waits for the extension to report the plan and billing period it belongs to.
public struct PendingUsed: Equatable, Sendable {
    /// Long enough for the extension to name a new plan, short enough that the figure is still true.
    public static let lifetime: TimeInterval = 60

    private struct Entry: Equatable, Sendable {
        let used: Bytes
        let typed: Date
        let period: PlanPeriod
    }

    private var entries: [UUID: Entry] = [:]

    public init() {}

    public mutating func hold(_ used: Bytes, for plan: Plan, at now: Date, calendar: Calendar) {
        entries[plan.id] = Entry(used: used, typed: now, period: plan.period(containing: now, calendar: calendar))
    }

    public mutating func discard(for planID: UUID) {
        entries[planID] = nil
    }

    /// A poll started before an edit can still describe the old schedule.
    public mutating func take(onPlan planID: UUID?, period: PeriodSnapshot?, at now: Date, calendar: Calendar) -> Bytes?
    {
        entries = entries.filter { now < $0.value.period.end && now.timeIntervalSince($0.value.typed) < Self.lifetime }
        guard let planID, let period, let entry = entries[planID], entry.period.matches(period, calendar: calendar)
        else { return nil }
        return entries.removeValue(forKey: planID)?.used
    }
}
