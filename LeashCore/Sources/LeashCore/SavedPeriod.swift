import Foundation

/// Where to read the selected plan's current period.
public enum PeriodSource: Equatable, Sendable {
    case live
    case offline
    case unsupported
    case saving
    case storageFailed
    case history(PeriodQuery)

    public init(plan: Plan, snapshot: FilterSnapshot?, now: Date, calendar: Calendar) {
        guard let snapshot, snapshot.configured else {
            self = .offline
            return
        }
        if snapshot.planID == plan.id {
            if snapshot.storage == .failing {
                self = .storageFailed
            } else {
                self = snapshot.period == nil ? .unsupported : .live
            }
            return
        }
        guard snapshot.answersHistory, let status = snapshot.historyStatus else {
            self = .unsupported
            return
        }
        if snapshot.storage == .failing {
            self = .storageFailed
        } else if let revision = status.revision(for: plan.id) {
            self = .history(PeriodQuery(plan: plan, now: now, calendar: calendar, revision: revision))
        } else {
            self = .saving
        }
    }
}

/// Midnight changes the split between today's bytes and the days a correction can adjust.
public struct PeriodQuery: Equatable, Sendable {
    public let request: HistoryRequest
    fileprivate let start: CalendarDay
    private let revision: UUID
    private let period: PlanPeriod
    private let today: Date

    init(plan: Plan, now: Date, calendar: Calendar, revision: UUID) {
        self.revision = revision
        period = plan.period(containing: now, calendar: calendar)
        start = CalendarDay(period.start, calendar: calendar)
        today = calendar.startOfDay(for: now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today).map(calendar.startOfDay) ?? period.end
        request = HistoryRequest(planID: plan.id, from: min(period.start, today), to: tomorrow)
    }

    public func read(_ history: UsageHistory) -> SavedPeriod {
        var before: Bytes = 0
        var current: Bytes = 0
        for hour in history.hours where hour.start >= request.from && hour.start < request.to {
            let bytes = max(0, hour.totals.total)
            if hour.start < today {
                before = before.saturatingAdd(bytes)
            } else {
                current = current.saturatingAdd(bytes)
            }
        }
        return SavedPeriod(query: self, before: before, today: current)
    }
}

/// Keep the raw counts so a new carrier figure replaces the previous correction.
public struct SavedPeriod: Equatable, Sendable {
    public let query: PeriodQuery
    fileprivate let before: Bytes
    /// The part of the total since midnight.
    public let today: Bytes

    public func used(for plan: Plan) -> Bytes {
        plan.usedBeforeToday(counted: before, start: query.start).saturatingAdd(today)
    }

    /// The large figure of a plan the Mac isn't on, where nothing counts today.
    public func figure(for plan: Plan, on now: Date, wording: Wording) -> PlanFigure {
        let renewal = wording.renewalDay(plan, on: now)
        return .period(
            used(for: plan), plan: plan, start: query.start, renewal: renewal,
            daysLeft: plan.daysLeft(on: now, calendar: wording.calendar),
            lines: ["left of \(wording.bytes(plan.size))", "renews \(renewal)"], wording: wording)
    }

    public func correcting(
        _ plan: Plan, to used: Bytes, snapshot: FilterSnapshot?, now: Date, calendar: Calendar
    ) -> Plan? {
        guard PeriodSource(plan: plan, snapshot: snapshot, now: now, calendar: calendar) == .history(query)
        else { return nil }
        let correction = UsageCorrection.reaching(
            used, start: query.start, countedBeforeToday: before, todayTotal: today)
        return plan.with(correction: correction)
    }
}
