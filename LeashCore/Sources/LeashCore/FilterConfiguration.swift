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

    public static let empty = FilterConfiguration(plans: [], rules: [:], topUps: [], countLocalTraffic: false)

    public init(plans: [Plan], rules: [UUID: [AppKey: AppRule]], topUps: [TopUp], countLocalTraffic: Bool) {
        self.plans = plans
        self.rules = rules
        self.topUps = topUps
        self.countLocalTraffic = countLocalTraffic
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

/// What the extension reports to the app. It names apps, never hosts.
public struct FilterSnapshot: Codable, Equatable, Sendable {
    /// False until the app sends a configuration, which a restarted extension no longer has.
    public var configured: Bool
    public var network: NetworkID?
    public var planID: UUID?
    public var counting: CountingSource
    public var todayTotal: UsageTotals
    public var todayLimit: Bytes?
    public var apps: [AppSnapshot]
    public var blockedAttempts: [AppKey: Date]

    public init(
        configured: Bool, network: NetworkID?, planID: UUID?, counting: CountingSource, todayTotal: UsageTotals,
        todayLimit: Bytes?, apps: [AppSnapshot], blockedAttempts: [AppKey: Date]
    ) {
        self.configured = configured
        self.network = network
        self.planID = planID
        self.counting = counting
        self.todayTotal = todayTotal
        self.todayLimit = todayLimit
        self.apps = apps
        self.blockedAttempts = blockedAttempts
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
