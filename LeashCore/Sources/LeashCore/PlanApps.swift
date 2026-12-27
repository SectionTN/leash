import Foundation

/// Every app of one plan, as the main window lists it. Use, cuts and attempts count only on the plan the Mac is on.
public struct PlanApps: Equatable, Sendable {
    /// Apps with a rule, with data today or with an attempt today, the Apple basics and Other left out.
    public var lines: [AppLine]
    /// The Apple basics in a fixed order, then Other.
    public var system: [AppLine]
    /// The apps the popover lists under Needs You: new apps that tried today and apps at their own limit.
    public var needsYou: Set<AppKey>
    /// Today's total on this plan, nil when the Mac isn't on it.
    public var today: Bytes?

    public init(
        plan: Plan, configuration: FilterConfiguration, snapshot: FilterSnapshot?, now: Date, calendar: Calendar,
        leash: AppKey?
    ) {
        let onThisPlan = snapshot?.planID == plan.id
        let rules = configuration.rules[plan.id] ?? [:]
        let day = CalendarDay(now, calendar: calendar)
        let attempts =
            onThisPlan ? (snapshot?.blockedAttempts ?? [:]).filter { calendar.isDate($0.value, inSameDayAs: now) } : [:]
        let snapshots: [AppKey: AppSnapshot] =
            onThisPlan
            ? Dictionary((snapshot?.apps ?? []).map { ($0.app, $0) }, uniquingKeysWith: { first, _ in first }) : [:]
        let extra = appTopUps(configuration.topUps, planID: plan.id, day: day)
        let newAppsWait = snapshot?.newAppsWait(for: configuration, at: now) ?? true
        func line(_ app: AppKey) -> AppLine {
            var row = Self.line(
                for: app, rules: rules, snapshots: snapshots, extra: extra, attempts: attempts, leash: leash)
            if newAppsWait, row.rule == nil, row.triedAt != nil, app != .other { row.cut = .unknown }
            return row
        }

        let system = Set(Self.systemOrder)
        let used = snapshots.values.filter { $0.today.total > 0 }.map(\.app)
        let keys = Set(rules.keys).union(used).union(attempts.keys).subtracting(system)
        lines = sorted(keys.map(line), by: .today, ascending: false, name: \.shortName)
        self.system = Self.systemOrder.map(line)

        let newApps = newAppsWait ? attempts.keys.filter { effectiveRule(for: $0, in: rules, leash: leash) == nil } : []
        let atLimit = snapshots.values.filter { $0.cut == .appLimit && line($0.app).limit != nil }.map(\.app)
        needsYou = Set(newApps).union(atLimit)
        today = onThisPlan ? snapshot?.todayTotal.total : nil
    }

    public func count(_ filter: AppFilter) -> Int {
        switch filter {
        case .all: lines.count + system.count
        case .needsYou: needsYou.count
        case .allowed, .alwaysAllowed, .blocked: lines.count { $0.rule?.state == filter.state }
        }
    }

    /// "All 11", "Needs You 1", then the bare state names. Needs You shows its count only when something waits.
    public func title(of filter: AppFilter) -> String {
        switch filter {
        case .all: "\(filter.title) \(count(.all))"
        case .needsYou: needsYou.isEmpty ? filter.title : "\(filter.title) \(needsYou.count)"
        case .allowed, .alwaysAllowed, .blocked: filter.title
        }
    }

    /// The lines a filter and a search keep, in list order. The search reads the name, the identifier and the developer.
    public func shown(
        _ filter: AppFilter, search: String, name: (AppKey) -> String, developer: (AppKey) -> String?
    ) -> [AppLine] {
        lines.filter { line in
            let kept =
                switch filter {
                case .all: true
                case .needsYou: needsYou.contains(line.app)
                case .allowed, .alwaysAllowed, .blocked: line.rule?.state == filter.state
                }
            return kept && Self.matches(line.app, search: search, name: name, developer: developer)
        }
    }

    /// The Apple basics and Other that a search keeps. They show under All only, since the user gives them no state.
    public func shownSystem(
        _ filter: AppFilter, search: String, name: (AppKey) -> String, developer: (AppKey) -> String?
    ) -> [AppLine] {
        guard filter == .all else { return [] }
        return system.filter { Self.matches($0.app, search: search, name: name, developer: developer) }
    }

    /// "11 apps · 600 MB today", with a word when the counts come from statistics.
    public func footer(_ wording: Wording, counting: CountingSource?) -> String {
        let total = count(.all)
        var parts = ["\(total) \(total == 1 ? "app" : "apps")"]
        if let today {
            parts.append("\(wording.bytes(today)) today")
            if counting == .statistics { parts.append("usage may be incomplete") }
        }
        return parts.joined(separator: " · ")
    }

    public static func matches(
        _ app: AppKey, search: String, name: (AppKey) -> String, developer: (AppKey) -> String?
    ) -> Bool {
        let text = search.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return true }
        return [name(app), identifier(of: app), developer(app) ?? ""].contains { $0.localizedStandardContains(text) }
    }

    /// The four Apple basics, then Other.
    static let systemOrder: [AppKey] =
        ["com.apple.mDNSResponder", "com.apple.trustd", "com.apple.apsd", "com.apple.timed"].map {
            AppKey.signed(team: "apple", identifier: $0)
        } + [.other]

    /// One app's line, shared with the popover so both read the same figures.
    static func line(
        for app: AppKey, rules: [AppKey: AppRule], snapshots: [AppKey: AppSnapshot], extra: [AppKey: Bytes],
        attempts: [AppKey: Date], leash: AppKey?
    ) -> AppLine {
        let rule = effectiveRule(for: app, in: rules, leash: leash)
        return AppLine(
            app: app, today: snapshots[app]?.today.total ?? 0, rule: rule,
            limit: rule?.dailyLimit.map { $0.saturatingAdd(extra[app] ?? 0) }, cut: snapshots[app]?.cut,
            triedAt: attempts[app])
    }

    private static func identifier(of app: AppKey) -> String {
        switch app {
        case .signed(_, let identifier), .identifier(let identifier): identifier
        case .named(let name): name
        case .simulator: "simulator"
        case .other: "other"
        }
    }
}
