import Foundation

/// Today on the plan the Mac is on, as the popover shows it: the gauge's figures, what needs the user, and the top apps.
public struct PlanDigest: Equatable, Sendable {
    /// How many apps the popover lists by use. The main window shows the rest.
    public static let shownApps = 5

    public var plan: Plan
    public var network: NetworkID
    public var period: PeriodSnapshot?
    public var used: Bytes
    /// Today's top-ups included.
    public var limit: Bytes
    /// Today's top-ups for the whole plan.
    public var topUp: Bytes
    public var counting: CountingSource
    public var countOnly: Bool
    public var notices: [Notice]
    public var apps: [AppLine]
    /// The Apple basics and the bytes no app claimed, shown as one row.
    public var systemAndOther: Bytes

    public var left: Bytes { max(0, limit.saturatingAdd(-used)) }
    public var isOver: Bool { used >= limit }
    public var allowance: Bytes { limit.saturatingAdd(-topUp) }
    public var leftThisMorning: Bytes? { period.map { max(0, plan.size.saturatingAdd(-$0.usedBeforeToday)) } }
    public var periodUsed: Bytes? { period.map { $0.usedBeforeToday.saturatingAdd(used) } }

    /// Nil unless the snapshot is on a plan this configuration holds. Rules come from the configuration, so an edit shows at once.
    public init?(snapshot: FilterSnapshot, configuration: FilterConfiguration, now: Date, calendar: Calendar) {
        guard let planID = snapshot.planID, let network = snapshot.network, let limit = snapshot.todayLimit,
            let plan = configuration.plans.first(where: { $0.id == planID })
        else { return nil }
        let rules = configuration.rules[planID] ?? [:]
        let today = CalendarDay(now, calendar: calendar)
        let attempts = snapshot.blockedAttempts.filter { calendar.isDate($0.value, inSameDayAs: now) }
        let system = AppleBasics.essentials.union([.other])

        let byUse = snapshot.apps.filter { !system.contains($0.app) && $0.today.total > 0 }.sorted {
            $0.today.total != $1.today.total ? $0.today.total > $1.today.total : $0.app.shortName < $1.app.shortName
        }
        let shown = byUse.prefix(Self.shownApps).map {
            AppLine(
                app: $0.app, today: $0.today.total, rule: effectiveRule(for: $0.app, in: rules), cut: $0.cut,
                triedAt: attempts[$0.app])
        }
        let shownApps = Set(shown.map(\.app))
        let snapshots = Dictionary(snapshot.apps.map { ($0.app, $0) }, uniquingKeysWith: { first, _ in first })
        let blockedTried = attempts.filter {
            !shownApps.contains($0.key) && effectiveRule(for: $0.key, in: rules)?.state == .blocked
        }.sorted { $0.value > $1.value }.map {
            AppLine(
                app: $0.key, today: snapshots[$0.key]?.today.total ?? 0, rule: effectiveRule(for: $0.key, in: rules),
                cut: snapshots[$0.key]?.cut, triedAt: $0.value)
        }

        let newApps = attempts.filter { effectiveRule(for: $0.key, in: rules) == nil }.sorted { $0.value > $1.value }
            .map { Notice.newApp($0.key, triedAt: $0.value) }
        let limitCuts = snapshot.apps.filter { $0.cut == .appLimit }.sorted { $0.app.shortName < $1.app.shortName }
            .compactMap { app -> Notice? in
                guard let limit = effectiveRule(for: app.app, in: rules)?.dailyLimit else { return nil }
                return .limitReached(app.app, limit: limit, triedAt: attempts[app.app])
            }

        self.plan = plan
        self.network = network
        period = snapshot.period
        used = snapshot.todayTotal.total
        self.limit = limit
        topUp = configuration.topUps.filter { $0.planID == planID && $0.day == today && $0.app == nil }
            .reduce(0) { $0.saturatingAdd($1.bytes) }
        counting = snapshot.counting
        countOnly = configuration.activePause(at: now)?.mode == .countOnly
        notices = newApps + limitCuts
        apps = shown + blockedTried
        systemAndOther = snapshot.apps.filter { system.contains($0.app) }.reduce(0) { $0.saturatingAdd($1.today.total) }
    }

    /// "Plan · Wi‑Fi · renews 14 Dec"
    public func headerLine(_ wording: Wording) -> String {
        let head = "Plan · \(network.interfaceType.displayName)"
        if countOnly { return head + " · counting only" }
        return period.map { head + " · renews \(wording.day($0.end))" } ?? head
    }

    public func usedLine(_ wording: Wording) -> String {
        "\(wording.bytes(used)) of \(wording.bytes(limit)) used"
    }

    /// How the day's allowance was worked out. Nil without the period figures.
    public func sumLine(_ wording: Wording) -> String? {
        guard let period, let leftThisMorning else { return nil }
        let left = wording.bytes(leftThisMorning, rounding: .down)
        let perDay = wording.bytes(allowance, rounding: .down)
        return "\(left) left this morning ÷ \(wording.dayCount(period.daysLeft)) = \(perDay) a day"
    }

    public func topUpLine(_ wording: Wording) -> String? {
        guard topUp > 0 else { return nil }
        return "Includes a \(wording.bytes(topUp)) top-up. Tomorrow's allowance is worked out again from what's left."
    }

    /// The gauge as one VoiceOver element.
    public func gaugeAccessibility(_ wording: Wording) -> String {
        "Today: \(wording.spoken(used)) used of \(wording.spoken(limit)). \(wording.spoken(left, rounding: .down)) left."
    }
}
