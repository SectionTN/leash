import Foundation

/// What a notification can be about, one switch each, so a single new app and a summary share one.
public enum MomentKind: String, CaseIterable, Codable, Sendable {
    case eightyPercent, usedUp, newApps, appLimit, renewed, hotspot, stopped

    /// Every switch starts on but renewals.
    public var isOnByDefault: Bool { self != .renewed }
}

/// Why Leash stopped, as a notification tells it.
public enum StopCause: String, Codable, Sendable {
    case off, notResponding

    /// Nil while Leash runs or its state isn't known yet.
    public init?(_ status: LeashStatus) {
        switch status {
        case .filterOff, .setupNeeded: self = .off
        case .unreachable: self = .notResponding
        case .loading, .paused, .checkingNetwork, .notConnected, .unidentified, .notPlan, .onPlan: return nil
        }
    }
}

/// Something worth a notification, with the figures its words and buttons need.
public enum Moment: Hashable, Sendable {
    case eightyPercent(plan: UUID, planName: String, left: Bytes, day: CalendarDay)
    case usedUp(plan: UUID, planName: String, day: CalendarDay)
    case newApp(plan: UUID, planName: String, app: AppKey)
    /// Two or more apps, in key order.
    case newApps(plan: UUID, planName: String, apps: [AppKey])
    case appLimit(plan: UUID, app: AppKey, limit: Bytes, day: CalendarDay)
    case renewed(plan: UUID, planName: String, left: Bytes, days: Int, perDay: Bytes)
    case hotspot(NetworkID)
    case stopped(StopCause)

    public var kind: MomentKind {
        switch self {
        case .eightyPercent: .eightyPercent
        case .usedUp: .usedUp
        case .newApp, .newApps: .newApps
        case .appLimit: .appLimit
        case .renewed: .renewed
        case .hotspot: .hotspot
        case .stopped: .stopped
        }
    }

    /// The plan the moment is about. Nil for the hotspot hint and a stop.
    public var plan: UUID? {
        switch self {
        case .eightyPercent(let plan, _, _, _), .usedUp(let plan, _, _), .newApp(let plan, _, _),
            .newApps(let plan, _, _), .appLimit(let plan, _, _, _), .renewed(let plan, _, _, _, _):
            plan
        case .hotspot, .stopped: nil
        }
    }
}

/// Everything the tracker reads at one update.
public struct MomentInput: Sendable {
    /// The status the popover shows, so a notification never disagrees with it.
    public var status: LeashStatus
    public var configuration: FilterConfiguration
    /// macOS marks the current path as expensive, as it does for a hotspot.
    public var isExpensive: Bool
    /// Leash turned the filter off itself, so a stop isn't news.
    public var turnedOffByLeash: Bool
    /// The popover or a window is open and already says it.
    public var surfaceVisible: Bool
    /// The switches that are on.
    public var enabled: Set<MomentKind>

    public init(
        status: LeashStatus, configuration: FilterConfiguration, isExpensive: Bool, turnedOffByLeash: Bool,
        surfaceVisible: Bool, enabled: Set<MomentKind>
    ) {
        self.status = status
        self.configuration = configuration
        self.isExpensive = isExpensive
        self.turnedOffByLeash = turnedOffByLeash
        self.surfaceVisible = surfaceVisible
        self.enabled = enabled
    }
}
