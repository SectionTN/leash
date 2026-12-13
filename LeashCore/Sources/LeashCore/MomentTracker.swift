import Foundation

/// Decides which notifications are due at each status the app reads. Each moment is handled once, so none repeats or goes out late.
public struct MomentTracker: Codable, Equatable, Sendable {
    /// How long today's use stays at 80% before it is told, so a used up that follows takes its place.
    static let eightyPercentHold: TimeInterval = 60
    /// How long a stop lasts before it is told.
    static let stopHold: TimeInterval = 60
    /// A longer gap between updates, such as a sleep, starts a stop's minute again.
    static let longestGap: TimeInterval = 30

    private(set) var plans: [UUID: PlanRecord] = [:]
    /// Networks the hotspot hint was due for.
    private var askedNetworks: Set<NetworkID> = []
    /// Never saved, so a relaunch can't tell a stop it didn't see begin.
    var stop = StopWatch()

    public init() {}

    /// A saved tracker, or a fresh one when the data is missing or can't be read.
    public init(restoring data: Data?) {
        self = data.flatMap { try? JSONDecoder.leash.decode(Self.self, from: $0) } ?? Self()
    }

    /// A field that is missing or damaged starts fresh on its own.
    public init(from decoder: any Decoder) throws {
        guard let container = try? decoder.container(keyedBy: CodingKeys.self) else { return }
        plans = (try? container.decodeIfPresent([UUID: PlanRecord].self, forKey: .plans)) ?? [:]
        askedNetworks = (try? container.decodeIfPresent(Set<NetworkID>.self, forKey: .askedNetworks)) ?? []
    }

    private enum CodingKeys: String, CodingKey {
        case plans, askedNetworks
    }

    /// Equal when what is saved is equal, so the app saves only a real change.
    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.plans == rhs.plans && lhs.askedNetworks == rhs.askedNetworks
    }

    /// The moments to post now, in switch order. Everything due is marked handled even when it isn't returned.
    public mutating func update(_ input: MomentInput, now: Date, calendar: Calendar) -> [Moment] {
        let today = CalendarDay(now, calendar: calendar)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: now).map { CalendarDay($0, calendar: calendar) }
        dropOldRecords(keeping: input.configuration, from: yesterday ?? today, calendar: calendar)
        forgetChangedRules(input.configuration)
        var due: [Moment] = []
        switch input.status {
        case .onPlan(let digest):
            due += planMoments(digest, input: input, now: now, today: today)
        case .notPlan(let network):
            if input.isExpensive && askedNetworks.insert(network).inserted { due.append(.hotspot(network)) }
        case .loading, .setupNeeded, .filterOff, .unreachable, .paused, .checkingNetwork, .notConnected, .unidentified:
            break
        }
        if let cause = stop.update(input.status, turnedOffByLeash: input.turnedOffByLeash, now: now) {
            due.append(.stopped(cause))
        }
        guard !input.surfaceVisible else { return [] }
        return due.filter { input.enabled.contains($0.kind) }
    }

    private mutating func planMoments(
        _ digest: PlanDigest, input: MomentInput, now: Date, today: CalendarDay
    ) -> [Moment] {
        let plan = digest.plan
        var record = plans[plan.id] ?? PlanRecord()
        var day = record.days[today] ?? DayRecord()
        // Right after midnight the extension can still report yesterday's figures for a moment.
        let figuresAreToday = digest.period.map { Self.reportedDay($0) == today } ?? true
        var due: [Moment] = []

        if figuresAreToday {
            if digest.isOver {
                if !digest.countOnly && day.usedUpIsDue(limit: digest.limit) {
                    day.usedUpCount += 1
                    day.usedUpLimit = digest.limit
                    day.eightyPercentHandled = true
                    due.append(.usedUp(plan: plan.id, planName: plan.name, day: today))
                }
            } else if digest.limit > 0 && digest.used >= AllowanceThreshold.eightyPercent.mark(of: digest.limit) {
                if input.surfaceVisible || !input.enabled.contains(.eightyPercent) {
                    day.eightyPercentHandled = true
                } else if !day.eightyPercentHandled {
                    if let since = day.eightyPercentSince, since <= now {
                        if now.timeIntervalSince(since) >= Self.eightyPercentHold {
                            day.eightyPercentHandled = true
                            due.append(
                                .eightyPercent(plan: plan.id, planName: plan.name, left: digest.left, day: today))
                        }
                    } else {
                        day.eightyPercentSince = now
                    }
                }
            } else {
                day.eightyPercentSince = nil
            }
        }

        var waiting: Set<AppKey> = []
        for case .newApp(let app, let triedAt) in digest.notices {
            waiting.insert(app)
            guard record.newApps.lastAttempts[app].map({ triedAt > $0 }) ?? true else { continue }
            record.newApps.noteBlocked(app, at: triedAt)
        }
        for app in record.newApps.waiting.subtracting(waiting) { record.newApps.forget(app) }
        if input.surfaceVisible || !input.enabled.contains(.newApps) { record.newApps.markSeen() }
        if let apps = record.newApps.takeDigest(at: now) {
            let sorted = apps.sorted { String(describing: $0) < String(describing: $1) }
            due.append(
                sorted.count == 1
                    ? .newApp(plan: plan.id, planName: plan.name, app: sorted[0])
                    : .newApps(plan: plan.id, planName: plan.name, apps: sorted))
        }

        // Nothing is stopped while just counting.
        if figuresAreToday && !digest.countOnly {
            for case .limitReached(let app, let limit, _) in digest.notices where !day.appLimits.contains(app) {
                day.appLimits.insert(app)
                due.append(.appLimit(plan: plan.id, app: app, limit: limit, day: today))
            }
        }

        if let period = digest.period {
            // A one-day plan renews every midnight, which isn't news.
            if let last = record.periodStart, Self.precedes(last, period.start), plan.periodDays > 1 {
                due.append(
                    .renewed(
                        plan: plan.id, planName: plan.name, left: digest.leftThisMorning ?? plan.size,
                        days: period.daysLeft, perDay: digest.allowance))
            }
            record.periodStart = period.start
        }

        record.days[today] = day
        plans[plan.id] = record
        return due
    }

    /// Drops removed plans, days before `oldest` and attempts from then, with the apps that waited on them.
    private mutating func dropOldRecords(
        keeping configuration: FilterConfiguration, from oldest: CalendarDay, calendar: Calendar
    ) {
        let ids = Set(configuration.plans.map(\.id))
        plans = plans.filter { ids.contains($0.key) }.mapValues { record in
            var record = record
            record.days = record.days.filter { !Self.precedes($0.key, oldest) }
            for app in record.newApps.waiting {
                if let attempt = record.newApps.lastAttempts[app],
                    Self.precedes(CalendarDay(attempt, calendar: calendar), oldest)
                {
                    record.newApps.forget(app)
                }
            }
            return record
        }
    }

    /// An app whose rule changed on a plan can be named again there.
    private mutating func forgetChangedRules(_ configuration: FilterConfiguration) {
        for plan in configuration.plans {
            var record = plans[plan.id] ?? PlanRecord()
            let states = (configuration.rules[plan.id] ?? [:]).mapValues(\.state)
            for app in Set(states.keys).union(record.ruleStates.keys) where states[app] != record.ruleStates[app] {
                record.newApps.forget(app)
            }
            record.ruleStates = states
            plans[plan.id] = record
        }
    }

    /// The day the extension's figures are for: the period's end less the days left, today included.
    private static func reportedDay(_ period: PeriodSnapshot) -> CalendarDay? {
        var fixed = Calendar(identifier: .gregorian)
        fixed.timeZone = .gmt
        return fixed.date(byAdding: .day, value: -period.daysLeft, to: period.end.start(in: fixed))
            .map { CalendarDay($0, calendar: fixed) }
    }

    private static func precedes(_ first: CalendarDay, _ second: CalendarDay) -> Bool {
        (first.year, first.month, first.day) < (second.year, second.month, second.day)
    }
}

/// What the tracker keeps for one plan.
struct PlanRecord: Codable, Equatable, Sendable {
    var days: [CalendarDay: DayRecord] = [:]
    /// New apps that tried on this plan, batched into one summary every ten minutes.
    var newApps = BlockedDigest()
    /// The first day of the last period seen. Nil until the plan is first seen.
    var periodStart: CalendarDay?
    /// Each app's rule state at the last update.
    var ruleStates: [AppKey: AppState] = [:]
}

/// What the tracker keeps for one plan on one day.
struct DayRecord: Codable, Equatable, Sendable {
    /// When today's use was first seen at 80% or more.
    var eightyPercentSince: Date?
    var eightyPercentHandled = false
    var usedUpCount = 0
    /// The limit the last used up was told at.
    var usedUpLimit: Bytes?
    /// Apps already told about their own limit.
    var appLimits: Set<AppKey> = []

    /// Once a day, and once more when data added after it ran out too.
    func usedUpIsDue(limit: Bytes) -> Bool {
        usedUpCount == 0 || (usedUpCount == 1 && usedUpLimit.map { limit > $0 } == true)
    }
}

/// A stop of Leash this process saw begin, timed across updates.
struct StopWatch: Equatable, Sendable {
    /// Leash was seen running since launch.
    var watched = false
    var since: Date?
    var told = false
    var lastUpdate: Date?

    /// The cause once a watched stop has lasted over a minute of close updates. Once per stop, which ends when Leash runs again.
    mutating func update(_ status: LeashStatus, turnedOffByLeash: Bool, now: Date) -> StopCause? {
        let gap = lastUpdate.map { now.timeIntervalSince($0) }
        lastUpdate = now
        if let gap, gap < 0 || gap > MomentTracker.longestGap { since = nil }
        guard let cause = StopCause(status) else {
            if status.isRunning {
                watched = true
                since = nil
                told = false
            }
            return nil
        }
        guard watched, !told, !turnedOffByLeash else {
            since = nil
            return nil
        }
        guard let since else {
            self.since = now
            return nil
        }
        guard now.timeIntervalSince(since) > MomentTracker.stopHold else { return nil }
        told = true
        return cause
    }
}

extension LeashStatus {
    /// Leash filters, on any network. A pause is the user's choice, not a stop.
    fileprivate var isRunning: Bool {
        switch self {
        case .loading, .setupNeeded, .filterOff, .unreachable: false
        case .paused, .checkingNetwork, .notConnected, .unidentified, .notPlan, .onPlan: true
        }
    }
}
