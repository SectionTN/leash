public enum AppState: String, Codable, Sendable {
    case allowed, essential, blocked
}

public enum DropReason: Codable, Equatable, Sendable {
    case unknown, blocked, appLimit, allowance
}

/// `pass` leaves a flow alone. `watch` links the flow's connection to its app so its packets count, and keeps the flow so it can be cut.
public enum Verdict: Equatable, Sendable {
    case pass, watch
    case drop(DropReason)
}

/// Today's usage on the plan, with top-ups already added to the limits.
public struct UsageContext: Equatable, Sendable {
    public var todayBytes: Bytes
    public var todayLimit: Bytes
    public var appTodayBytes: Bytes
    /// Nil when the app has no limit of its own.
    public var appLimit: Bytes?

    public init(todayBytes: Bytes, todayLimit: Bytes, appTodayBytes: Bytes, appLimit: Bytes?) {
        self.todayBytes = todayBytes
        self.todayLimit = todayLimit
        self.appTodayBytes = appTodayBytes
        self.appLimit = appLimit
    }
}

/// Decides a flow. A nil state is a new app, Allowed under Allow and Count. Without blocking, every app on the plan is counted.
public func decide(
    state: AppState?, onPlan: Bool, blocking: Bool = true, newApps: NewAppPolicy = .block, usage: UsageContext
) -> Verdict {
    guard onPlan else { return .pass }
    guard blocking else { return .watch }
    guard let state = state ?? (newApps == .allowAndCount ? .allowed : nil) else { return .drop(.unknown) }
    if state == .blocked { return .drop(.blocked) }
    if let limit = usage.appLimit, usage.appTodayBytes >= limit { return .drop(.appLimit) }
    if state == .essential && usage.todayBytes >= usage.todayLimit { return .drop(.allowance) }
    return .watch
}

/// Decides a flow whose app can't be named, whatever the new-app choice. It is watched while a pause or an unknown plan may still end.
public func decideUnidentified(onPlan: Bool, undecided: Bool, blocking: Bool) -> Verdict {
    guard onPlan else { return undecided ? .watch : .pass }
    return blocking ? .drop(.unknown) : .watch
}

/// Decides the unidentified flows kept earlier, as a new one is decided. A lost network forgets none: it may come back as the plan.
public func decideKeptUnidentified(onPlan: Bool, undecided: Bool, networkNamed: Bool, blocking: Bool) -> Verdict {
    decideUnidentified(onPlan: onPlan, undecided: undecided || !networkNamed, blocking: blocking)
}
