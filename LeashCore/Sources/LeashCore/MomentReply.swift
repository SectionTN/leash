import Foundation

/// What a notification's buttons act on, carried as JSON in its user info.
public struct MomentTarget: Codable, Hashable, Sendable {
    public var kind: MomentKind
    public var plan: UUID?
    public var app: AppKey?
    public var apps: [AppKey]?
    public var network: NetworkID?
    /// The day the figures were for, so an Add button pressed later never adds to the wrong day.
    public var day: CalendarDay?
    /// The limit shown when the app ran out, including any top-ups.
    public var limit: Bytes?

    public init(
        kind: MomentKind, plan: UUID?, app: AppKey?, day: CalendarDay?, limit: Bytes? = nil, apps: [AppKey]? = nil,
        network: NetworkID? = nil
    ) {
        self.kind = kind
        self.plan = plan
        self.app = app
        self.apps = apps
        self.network = network
        self.day = day
        self.limit = limit
    }

    func matchesAppLimit(in configuration: FilterConfiguration, plan: UUID, today: CalendarDay) -> Bool {
        guard let app, let rule = configuration.rules[plan]?[app], rule.state != .blocked,
            let base = rule.dailyLimit
        else { return false }
        let extra = appTopUps(configuration.topUps, planID: plan, day: today)[app] ?? 0
        return base.saturatingAdd(extra) == limit
    }
}

extension Moment {
    public var target: MomentTarget {
        switch self {
        case .eightyPercent(let plan, _, _, let day), .usedUp(let plan, _, let day):
            MomentTarget(kind: kind, plan: plan, app: nil, day: day)
        case .newApp(let plan, _, let app):
            MomentTarget(kind: kind, plan: plan, app: app, day: nil)
        case .appLimit(let plan, let app, let limit, let day):
            MomentTarget(kind: kind, plan: plan, app: app, day: day, limit: limit)
        case .newApps(let plan, _, let apps):
            MomentTarget(kind: kind, plan: plan, app: nil, day: nil, apps: apps)
        case .renewed(let plan, _, _, _, _):
            MomentTarget(kind: kind, plan: plan, app: nil, day: nil)
        case .hotspot(let network):
            MomentTarget(kind: kind, plan: nil, app: nil, day: nil, network: network)
        case .stopped:
            MomentTarget(kind: kind, plan: nil, app: nil, day: nil)
        }
    }
}

/// What the app does when a notification or one of its buttons is clicked.
public enum MomentReply: Equatable, Sendable {
    case setState(AppState, app: AppKey, plan: UUID)
    /// Nil app adds to the whole plan's day.
    case addData(plan: UUID, app: AppKey?)
    case openPopover
    /// Nil plan opens on the plan the Mac is on.
    case openApps(plan: UUID?, filter: AppFilter)
    case openAddPlan(NetworkID)
    case nothing

    /// A nil button is a click on the notification itself. A notification can outlive its plan or its day, so both are checked.
    public static func answering(
        _ button: MomentButton?, target: MomentTarget, configuration: FilterConfiguration, today: CalendarDay
    ) -> MomentReply {
        let plan = target.plan.flatMap { id in configuration.plans.contains { $0.id == id } ? id : nil }
        switch button {
        case .allow, .keepBlocked:
            guard target.kind == .newApps, let plan, let app = target.app, configuration.rules[plan]?[app] == nil
            else { return .nothing }
            if let day = target.day, day != today {
                return button == .allow ? .openApps(plan: plan, filter: .all) : .nothing
            }
            return .setState(button == .allow ? .allowed : .blocked, app: app, plan: plan)
        case .addData:
            guard target.kind == .usedUp || target.kind == .appLimit else { return .nothing }
            guard let plan, target.day == today else { return .openPopover }
            if target.kind == .usedUp { return .addData(plan: plan, app: nil) }
            guard let app = target.app, target.matchesAppLimit(in: configuration, plan: plan, today: today)
            else { return .openPopover }
            return .addData(plan: plan, app: app)
        case .review: return .openApps(plan: plan, filter: .needsYou)
        case .openLeash: return .openApps(plan: nil, filter: .all)
        case .addPlan:
            guard target.kind == .hotspot else { return .nothing }
            return target.network.map(Self.openAddPlan) ?? .openPopover
        // The tracker never asks about that network again.
        case .noPlan: return .nothing
        case nil:
            switch target.kind {
            case .eightyPercent, .usedUp, .appLimit, .stopped: return .openPopover
            case .newApps: return .openApps(plan: plan, filter: .needsYou)
            case .renewed: return .openApps(plan: plan, filter: .all)
            case .hotspot: return target.network.map(Self.openAddPlan) ?? .openPopover
            }
        }
    }
}
