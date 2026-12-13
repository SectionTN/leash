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

    /// Apply the new period's count and remove the selected networks in one save.
    public mutating func finishEdit(
        of plan: Plan, in configuration: inout FilterConfiguration, removing networks: Set<NetworkID>,
        snapshot: FilterSnapshot?, at now: Date, calendar: Calendar
    ) -> Bool {
        guard let index = configuration.plans.firstIndex(of: plan),
            networks.isEmpty || networks.isStrictSubset(of: plan.networks),
            let snapshot, snapshot.configured, snapshot.storage == .saved,
            snapshot.planID == plan.id, let period = snapshot.period,
            let used = take(onPlan: plan.id, period: period, at: now, calendar: calendar)
        else { return false }
        let correction = UsageCorrection.reaching(used, period: period, todayTotal: snapshot.todayTotal.total)
        configuration.plans[index] = plan.with(correction: correction).with(
            networks: plan.networks.subtracting(networks))
        return true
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
