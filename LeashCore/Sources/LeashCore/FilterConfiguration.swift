import Foundation

/// Extra bytes for one day, for the whole plan or one app.
public struct TopUp: Codable, Hashable, Sendable {
    public var planID: UUID
    public var day: CalendarDay
    /// Nil adds to the day's allowance.
    public var app: AppKey?
    public var bytes: Bytes

    public init(planID: UUID, day: CalendarDay, app: AppKey?, bytes: Bytes) {
        self.planID = planID
        self.day = day
        self.app = app
        self.bytes = bytes
    }
}

/// Everything the app tells the extension: plans, rules per plan and top-ups.
public struct FilterConfiguration: Codable, Equatable, Sendable {
    public var plans: [Plan]
    public var rules: [UUID: [AppKey: AppRule]]
    public var topUps: [TopUp]
    /// Honored only by Debug builds of the extension, for tests against a LAN peer.
    public var countLocalTraffic: Bool
    /// Kept after it ends, and inert from then on.
    public var pause: Pause?
    public var newApps: NewAppPolicy

    public static let empty = FilterConfiguration(plans: [], rules: [:], topUps: [], countLocalTraffic: false)

    public init(
        plans: [Plan], rules: [UUID: [AppKey: AppRule]], topUps: [TopUp], countLocalTraffic: Bool, pause: Pause? = nil,
        newApps: NewAppPolicy = .block
    ) {
        self.plans = plans
        self.rules = rules
        self.topUps = topUps
        self.countLocalTraffic = countLocalTraffic
        self.pause = pause
        self.newApps = newApps
    }

    /// A missing, unknown or damaged new-app choice decodes as blocking, so nothing is let through by mistake.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            plans: try container.decode([Plan].self, forKey: .plans),
            rules: try container.decode([UUID: [AppKey: AppRule]].self, forKey: .rules),
            topUps: try container.decode([TopUp].self, forKey: .topUps),
            countLocalTraffic: try container.decode(Bool.self, forKey: .countLocalTraffic),
            pause: try container.decodeIfPresent(Pause.self, forKey: .pause),
            newApps: (try? container.decodeIfPresent(NewAppPolicy.self, forKey: .newApps)) ?? .block)
    }

    public func activePause(at now: Date) -> Pause? {
        pause.flatMap { $0.isActive(at: now) ? $0 : nil }
    }

    public func effectiveNewApps(for snapshot: FilterSnapshot?) -> NewAppPolicy {
        policy(for: snapshot?.planID, snapshot: snapshot)
    }
}

/// Where the extension's byte counts come from right now.
public enum CountingSource: String, Codable, Sendable {
    case packets, statistics, off
}

public struct AppSnapshot: Codable, Equatable, Sendable {
    public var app: AppKey
    public var today: UsageTotals
    public var rule: AppRule?
    public var cut: DropReason?

    public init(app: AppKey, today: UsageTotals, rule: AppRule?, cut: DropReason?) {
        self.app = app
        self.today = today
        self.rule = rule
        self.cut = cut
    }
}

/// The plan period the extension works today's allowance out from.
public struct PeriodSnapshot: Codable, Equatable, Sendable {
    public var start: CalendarDay
    /// The day after the period's last.
    public var end: CalendarDay
    /// Today included.
    public var daysLeft: Int
    /// Leash's own count from the period's first day to today's start.
    public var countedBeforeToday: Bytes
    /// The same with the plan's correction. The allowance is worked out from this.
    public var usedBeforeToday: Bytes

    public init(start: CalendarDay, end: CalendarDay, daysLeft: Int, countedBeforeToday: Bytes, usedBeforeToday: Bytes)
    {
        self.start = start
        self.end = end
        self.daysLeft = daysLeft
        self.countedBeforeToday = countedBeforeToday
        self.usedBeforeToday = usedBeforeToday
    }
}

/// What the extension reports to the app. It names apps, never hosts.
public struct FilterSnapshot: Codable, Equatable, Sendable {
    /// False while the extension has no configuration: none was ever sent, or its saved copy couldn't be read.
    public var configured: Bool
    public var network: NetworkID?
    public var planID: UUID?
    public var counting: CountingSource
    public var todayTotal: UsageTotals
    public var todayLimit: Bytes?
    public var apps: [AppSnapshot]
    public var blockedAttempts: [AppKey: Date]
    /// Nil off a plan.
    public var period: PeriodSnapshot?
    /// An interface is up and its network isn't identified yet.
    public var checkingNetwork: Bool
    /// macOS marks the current path as expensive, as it does for a hotspot.
    public var isExpensive: Bool
    public var storage: StorageHealth
    /// Nil when the extension can't say which saved counts are current.
    public var historyStatus: HistoryStatus?
    /// Which calls and choices the extension knows. A snapshot without it comes from the first release.
    public var serviceVersion: Int

    /// The fourth version never cuts Leash's own traffic.
    public static let currentServiceVersion = 4
    /// The third version understands a separate new-app choice on each plan.
    public var followsPlanPolicy: Bool { serviceVersion >= 3 }

    /// Leash's own key while this extension never cuts it. Nil otherwise, so Leash shows and can be allowed like any app.
    public func alwaysAllowed(_ leash: AppKey?) -> AppKey? {
        serviceVersion >= 4 ? leash : nil
    }

    public var answersHistory: Bool { serviceVersion >= 2 }
    public var followsNewAppPolicy: Bool { serviceVersion >= 2 }

    public init(
        configured: Bool, network: NetworkID?, planID: UUID?, counting: CountingSource, todayTotal: UsageTotals,
        todayLimit: Bytes?, apps: [AppSnapshot], blockedAttempts: [AppKey: Date], period: PeriodSnapshot? = nil,
        checkingNetwork: Bool = false, isExpensive: Bool = false, storage: StorageHealth = .saved,
        historyStatus: HistoryStatus? = nil, serviceVersion: Int = currentServiceVersion
    ) {
        self.configured = configured
        self.network = network
        self.planID = planID
        self.counting = counting
        self.todayTotal = todayTotal
        self.todayLimit = todayLimit
        self.apps = apps
        self.blockedAttempts = blockedAttempts
        self.period = period
        self.checkingNetwork = checkingNetwork
        self.isExpensive = isExpensive
        self.storage = storage
        self.historyStatus = historyStatus
        self.serviceVersion = serviceVersion
    }

    /// Fields added after the first release decode to their defaults when missing. A damaged version reads as the first.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            configured: try container.decode(Bool.self, forKey: .configured),
            network: try container.decodeIfPresent(NetworkID.self, forKey: .network),
            planID: try container.decodeIfPresent(UUID.self, forKey: .planID),
            counting: try container.decode(CountingSource.self, forKey: .counting),
            todayTotal: try container.decode(UsageTotals.self, forKey: .todayTotal),
            todayLimit: try container.decodeIfPresent(Bytes.self, forKey: .todayLimit),
            apps: try container.decode([AppSnapshot].self, forKey: .apps),
            blockedAttempts: try container.decode([AppKey: Date].self, forKey: .blockedAttempts),
            period: try container.decodeIfPresent(PeriodSnapshot.self, forKey: .period),
            checkingNetwork: try container.decodeIfPresent(Bool.self, forKey: .checkingNetwork) ?? false,
            isExpensive: try container.decodeIfPresent(Bool.self, forKey: .isExpensive) ?? false,
            storage: try container.decodeIfPresent(StorageHealth.self, forKey: .storage) ?? .saved,
            historyStatus: try? container.decodeIfPresent(HistoryStatus.self, forKey: .historyStatus),
            serviceVersion: (try? container.decodeIfPresent(Int.self, forKey: .serviceVersion)) ?? 1)
    }

    /// True while the extension drops new apps: no count-only pause, and blocking chosen or an extension too old to follow the choice.
    public func newAppsWait(for configuration: FilterConfiguration, at now: Date) -> Bool {
        guard configuration.activePause(at: now)?.mode != .countOnly else { return false }
        return configuration.effectiveNewApps(for: self) == .block
    }
}

extension JSONEncoder {
    /// The encoding both sides of the XPC connection use.
    public static var leash: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = .sortedKeys
        return encoder
    }
}

extension JSONDecoder {
    public static var leash: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
