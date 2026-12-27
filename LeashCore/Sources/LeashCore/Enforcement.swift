/// What the user chose for one app on one plan.
public struct AppRule: Codable, Hashable, Sendable {
    public var state: AppState
    public var dailyLimit: Bytes?

    public init(state: AppState, dailyLimit: Bytes? = nil) {
        self.state = state
        self.dailyLimit = dailyLimit
    }
}

/// Apps to cut now with the reason, idle apps holding kept flows included. `todayLimit` includes today's top-ups.
public func appsToCut(
    rules: [AppKey: AppRule], appToday: [AppKey: Bytes], appsWithFlows: Set<AppKey>, appTopUps: [AppKey: Bytes],
    todayBytes: Bytes, todayLimit: Bytes, newApps: NewAppPolicy = .block, leash: AppKey?
) -> [AppKey: DropReason] {
    var cut: [AppKey: DropReason] = [:]
    for app in Set(appToday.keys).union(rules.keys).union(appsWithFlows) where app != .other {
        let rule = effectiveRule(for: app, in: rules, leash: leash)
        let usage = UsageContext(
            todayBytes: todayBytes, todayLimit: todayLimit, appTodayBytes: appToday[app] ?? 0,
            appLimit: rule?.dailyLimit.map { $0.saturatingAdd(appTopUps[app] ?? 0) })
        if case .drop(let reason) = decide(state: rule?.state, onPlan: true, newApps: newApps, usage: usage) {
            cut[app] = reason
        }
    }
    return cut
}

/// The rule that applies to the app. Leash itself, `leash` from `LeashItself.key(team:)`, is Essential whatever was stored.
public func effectiveRule(for app: AppKey, in rules: [AppKey: AppRule], leash: AppKey?) -> AppRule? {
    app == leash ? AppRule(state: .essential) : storedRule(for: app, in: rules)
}

/// The user's rule for the app, or Essential for Apple's basics when the user set none.
func storedRule(for app: AppKey, in rules: [AppKey: AppRule]) -> AppRule? {
    rules[app] ?? (AppleBasics.essentials.contains(app) ? AppRule(state: .essential) : nil)
}
