import Foundation

extension Plan {
    /// The same plan with new fields. A correction for the period holding `now` moves with it, so a date edit keeps it.
    public func edited(
        name: String, size: Bytes, periodDays: Int, startDay: CalendarDay, on now: Date, calendar: Calendar
    ) -> Plan {
        let draft = Plan(
            id: id, name: name, size: size, periodDays: periodDays, startDay: startDay, networks: networks,
            newApps: newApps)
        guard let correction, correction.periodStart == periodStartDay(containing: now, calendar: calendar) else {
            return draft
        }
        let moved = UsageCorrection(
            periodStart: draft.periodStartDay(containing: now, calendar: calendar), bytes: correction.bytes)
        return draft.with(correction: moved)
    }

    /// The same plan on other networks.
    public func with(networks: Set<NetworkID>) -> Plan {
        Plan(
            id: id, name: name, size: size, periodDays: periodDays, startDay: startDay, networks: networks,
            correction: correction, newApps: newApps)
    }

    /// The same plan with another correction.
    public func with(correction: UsageCorrection?) -> Plan {
        Plan(
            id: id, name: name, size: size, periodDays: periodDays, startDay: startDay, networks: networks,
            correction: correction, newApps: newApps)
    }
}
