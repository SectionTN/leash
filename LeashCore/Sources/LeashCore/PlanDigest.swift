import Foundation

/// Today on the plan the Mac is on, as the popover shows it: the gauge's figures, what needs the user, and the top apps.
public struct PlanDigest: Equatable, Sendable {
    /// How many apps the popover lists by use. The main window shows the rest.
    public static let shownApps = 5
    /// How many blocked apps that tried today the popover lists. The main window shows the rest.
    public static let shownBlocked = 3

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
    /// The apps using the most data today, whatever their state.
    public var apps: [AppLine]
    /// Blocked apps that tried today, newest first.
    public var blocked: [AppLine]
    /// Blocked apps that tried today beyond the ones listed.
    public var moreBlocked: Int
    /// The Apple basics and the bytes no app claimed, shown as one row.
    public var systemAndOther: Bytes

    public var left: Bytes { max(0, limit.saturatingAdd(-used)) }
    public var isOver: Bool { used >= limit }
    public var allowance: Bytes { limit.saturatingAdd(-topUp) }
    public var leftThisMorning: Bytes? { period.map { max(0, plan.size.saturatingAdd(-$0.usedBeforeToday)) } }
    public var periodUsed: Bytes? { period.map { $0.usedBeforeToday.saturatingAdd(used) } }
    public var newAppCount: Int { notices.count { if case .newApp = $0 { true } else { false } } }

    /// Nil unless the snapshot is on a plan this configuration holds. Rules come from the configuration, so an edit shows at once.
    /// `name` gives the name the user sees, so lists sort the way they read.
    public init?(
        snapshot: FilterSnapshot, configuration: FilterConfiguration, now: Date, calendar: Calendar,
        name: (AppKey) -> String = { $0.shortName }
    ) {
        guard let planID = snapshot.planID, let network = snapshot.network, let limit = snapshot.todayLimit,
            let plan = configuration.plans.first(where: { $0.id == planID })
        else { return nil }
        let rules = configuration.rules[planID] ?? [:]
        let today = CalendarDay(now, calendar: calendar)
        let attempts = snapshot.blockedAttempts.filter { calendar.isDate($0.value, inSameDayAs: now) }
        let system = AppleBasics.essentials.union([.other])
        let countOnly = configuration.activePause(at: now)?.mode == .countOnly
        let extra = appTopUps(configuration.topUps, planID: planID, day: today)
        let snapshots = Dictionary(snapshot.apps.map { ($0.app, $0) }, uniquingKeysWith: { first, _ in first })
        func line(_ app: AppKey) -> AppLine {
            let rule = effectiveRule(for: app, in: rules)
            return AppLine(
                app: app, today: snapshots[app]?.today.total ?? 0, rule: rule,
                limit: rule?.dailyLimit.map { $0.saturatingAdd(extra[app] ?? 0) }, cut: snapshots[app]?.cut,
                triedAt: attempts[app])
        }

        func byName(_ first: AppKey, _ second: AppKey) -> Bool {
            switch name(first).localizedStandardCompare(name(second)) {
            case .orderedAscending: true
            case .orderedDescending: false
            // Two apps can share a name, so the key settles it and the rows never swap between refreshes.
            case .orderedSame: String(describing: first) < String(describing: second)
            }
        }

        // A new app waits as a notice, but count-only lets it through, so its data shows in the list.
        let byUse = snapshot.apps.filter {
            !system.contains($0.app) && $0.today.total > 0
                && (countOnly || effectiveRule(for: $0.app, in: rules) != nil)
        }.sorted {
            $0.today.total != $1.today.total ? $0.today.total > $1.today.total : byName($0.app, $1.app)
        }
        let shown = byUse.prefix(Self.shownApps).map { line($0.app) }
        let shownApps = Set(shown.map(\.app))
        let blockedTried = attempts.filter {
            !shownApps.contains($0.key) && effectiveRule(for: $0.key, in: rules)?.state == .blocked
        }.sorted { $0.value > $1.value }.map { line($0.key) }

        // Count-only blocks nothing, so an earlier attempt no longer waits for the user.
        // Name order, so a retry never moves an Allow button under the pointer.
        let newApps =
            countOnly
            ? []
            : attempts.filter { effectiveRule(for: $0.key, in: rules) == nil }
                .sorted { byName($0.key, $1.key) }
                .map { Notice.newApp($0.key, triedAt: $0.value) }
        let limitCuts = snapshot.apps.filter { $0.cut == .appLimit }.sorted { byName($0.app, $1.app) }
            .compactMap { app -> Notice? in
                line(app.app).limit.map { .limitReached(app.app, limit: $0, triedAt: attempts[app.app]) }
            }

        self.plan = plan
        self.network = network
        period = snapshot.period
        used = snapshot.todayTotal.total
        self.limit = limit
        topUp = configuration.topUps.filter { $0.planID == planID && $0.day == today && $0.app == nil }
            .reduce(0) { $0.saturatingAdd($1.bytes) }
        counting = snapshot.counting
        self.countOnly = countOnly
        notices = newApps + limitCuts
        apps = shown
        blocked = Array(blockedTried.prefix(Self.shownBlocked))
        moreBlocked = max(0, blockedTried.count - Self.shownBlocked)
        systemAndOther = snapshot.apps.filter { system.contains($0.app) }.reduce(0) { $0.saturatingAdd($1.today.total) }
    }

    /// "Data plan · Wi‑Fi · renews 14 Dec"
    public func headerLine(_ wording: Wording) -> String {
        let head = "Data plan · \(network.interfaceType.displayName)"
        if countOnly { return head + " · just counting" }
        return period.map { head + " · renews \(wording.day($0.end))" } ?? head
    }

    public func usedLine(_ wording: Wording) -> String {
        "\(usedFigure(wording.bytes)) of \(wording.bytes(limit)) used"
    }

    /// While some is left, used never reads as the whole limit: 1.96 of 2 GB reads 1.9 GB, beside 40 MB left.
    private func usedFigure(_ text: (Bytes, FloatingPointRoundingRule) -> String) -> String {
        let nearest = text(used, .toNearestOrAwayFromZero)
        return used < limit && nearest == text(limit, .toNearestOrAwayFromZero) ? text(used, .down) : nearest
    }

    /// How the day's allowance was worked out. Nil without the period figures.
    public func sumLine(_ wording: Wording) -> String? {
        guard let period, let leftThisMorning else { return nil }
        let left = wording.bytes(leftThisMorning, rounding: .down)
        let perDay = wording.bytes(allowance, rounding: .down)
        return "\(left) left for \(wording.dayCount(period.daysLeft)), so \(perDay) a day"
    }

    public func topUpLine(_ wording: Wording) -> String? {
        guard topUp > 0 else { return nil }
        return "Includes \(wording.bytes(topUp)) you added today. Tomorrow's data is worked out again from what's left."
    }

    /// The gauge as one VoiceOver element.
    public func gaugeAccessibility(_ wording: Wording) -> String {
        let usedText = usedFigure(wording.spoken)
        return "Today: \(usedText) used of \(wording.spoken(limit)). \(wording.spoken(left, rounding: .down)) left."
    }
}
