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
    /// From 80% of today's data until it is used up.
    public var isLow: Bool {
        limit > 0 && !isOver && used >= AllowanceThreshold.eightyPercent.mark(of: limit)
    }
    public var allowance: Bytes { limit.saturatingAdd(-topUp) }
    public var leftThisMorning: Bytes? { period.map { max(0, plan.size.saturatingAdd(-$0.usedBeforeToday)) } }
    public var periodUsed: Bytes? { period.map { $0.usedBeforeToday.saturatingAdd(used) } }
    public var newAppsUsingData: Int
    public var newAppsLine: String? {
        guard newAppsUsingData > 0 else { return nil }
        return newAppsUsingData == 1 ? "1 new app used data today." : "\(newAppsUsingData) new apps used data today."
    }
    public var newAppCount: Int { notices.count { if case .newApp = $0 { true } else { false } } }

    /// Nil unless the snapshot is on a plan this configuration holds. Rules come from the configuration, so an edit shows at once.
    /// `name` gives the name the user sees, so lists sort the way they read.
    public init?(
        snapshot: FilterSnapshot, configuration: FilterConfiguration, now: Date, calendar: Calendar, leash: AppKey?,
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
        let newAppsWait = snapshot.newAppsWait(for: configuration, at: now)
        let extra = appTopUps(configuration.topUps, planID: planID, day: today)
        let snapshots = Dictionary(snapshot.apps.map { ($0.app, $0) }, uniquingKeysWith: { first, _ in first })
        func line(_ app: AppKey) -> AppLine {
            PlanApps.line(for: app, rules: rules, snapshots: snapshots, extra: extra, attempts: attempts, leash: leash)
        }

        // Each name is read once, so a name that changes while a list is sorted can't give the sort two answers.
        var names: [AppKey: String] = [:]
        func shownName(_ app: AppKey) -> String {
            if let known = names[app] { return known }
            let found = name(app)
            names[app] = found
            return found
        }

        func byName(_ first: AppKey, _ second: AppKey) -> Bool {
            switch shownName(first).localizedStandardCompare(shownName(second)) {
            case .orderedAscending: true
            case .orderedDescending: false
            // Two apps can share a name, so the key settles it and the rows never swap between refreshes.
            case .orderedSame: String(describing: first) < String(describing: second)
            }
        }

        // A new app waits as a notice, but count-only or Allow and Count lets it through, so its data shows in the list.
        let byUse = snapshot.apps.filter {
            !system.contains($0.app) && $0.today.total > 0
                && (!newAppsWait || effectiveRule(for: $0.app, in: rules, leash: leash) != nil)
        }.sorted {
            $0.today.total != $1.today.total ? $0.today.total > $1.today.total : byName($0.app, $1.app)
        }
        let shown = byUse.prefix(Self.shownApps).map { line($0.app) }
        let shownApps = Set(shown.map(\.app))
        let blockedTried = attempts.filter {
            !shownApps.contains($0.key) && effectiveRule(for: $0.key, in: rules, leash: leash)?.state == .blocked
        }.sorted { $0.value > $1.value }.map { line($0.key) }

        // A new app let through no longer waits for the user, even after an attempt from earlier or at the allowance.
        // Name order, so a retry never moves an Allow button under the pointer.
        let newApps =
            newAppsWait
            ? attempts.filter { effectiveRule(for: $0.key, in: rules, leash: leash) == nil }
                .sorted { byName($0.key, $1.key) }
                .map { Notice.newApp($0.key, triedAt: $0.value) }
            : []
        let limitCuts = snapshot.apps.filter { $0.cut == .appLimit }.sorted { byName($0.app, $1.app) }
            .compactMap { app -> Notice? in
                line(app.app).limit.map { .limitReached(app.app, limit: $0) }
            }

        newAppsUsingData =
            configuration.effectiveNewApps(for: snapshot) == .allowAndCount
            ? byUse.count { effectiveRule(for: $0.app, in: rules, leash: leash) == nil } : 0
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

    /// "Wi‑Fi · renews 14 Dec". The line under the figure says when Leash is just counting.
    public func headerLine(_ wording: Wording) -> String {
        let head = network.interfaceType.displayName
        return period.map { head + " · renews \(wording.day($0.end))" } ?? head
    }

    /// Why no app is blocked on a count-only day, or why apps are stopped on a used-up one.
    public var note: String? {
        if countOnly { return Self.countingNote }
        return isOver ? Self.stoppedNotes.joined(separator: " ") : nil
    }

    private static let countingNote = "Just counting, no app is blocked."
    private static let stoppedNotes = ["Apps are stopped until midnight.", "Always Allowed apps still work."]

    /// "left of 1 GB until midnight", with the big figure of what's left today.
    public func leftLine(_ wording: Wording) -> String {
        leftLines(wording).joined(separator: " ")
    }

    /// The same words in two rows, for a place beside the figure.
    func leftLines(_ wording: Wording) -> [String] {
        // Rounded down like the figure beside it and the plan's daily amount.
        let left = "left of \(wording.bytes(limit, rounding: .down))"
        if countOnly { return [left + ".", Self.countingNote] }
        return isOver ? Self.stoppedNotes : [left, "until midnight"]
    }

    public func usedLine(_ wording: Wording) -> String {
        "\(wording.used(used, of: limit)) used"
    }

    /// The day a pause leaves on the path. A pause can pass midnight, and then its data isn't today's.
    public func beforePauseLine(_ wording: Wording, isToday: Bool) -> String {
        "Before the pause: \(usedLine(wording))\(isToday ? " today" : "")."
    }

    /// How the day's allowance was worked out, for the gauge's help tag. Nil without the period figures.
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

    /// How today's data was worked out, then what the user added. Empty when there is nothing to explain.
    public func helpTag(_ wording: Wording) -> String {
        [sumLine(wording), topUpLine(wording)].compactMap { $0 }.joined(separator: "\n")
    }

    /// The gauge as one VoiceOver element.
    public func gaugeAccessibility(_ wording: Wording) -> String {
        let voice = wording.forVoiceOver
        let usedText = voice.usedFigure(used, of: limit)
        let limitText = voice.bytes(limit, rounding: .down)
        return "Today: \(usedText) used of \(limitText). \(voice.bytes(left, rounding: .down)) left."
    }
}
