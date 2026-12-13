import Foundation

/// Bytes for one plan during the hour that starts at `start`, every app together.
public struct HourUsage: Codable, Equatable, Sendable {
    public let start: Date
    public let totals: UsageTotals

    public init(start: Date, totals: UsageTotals) {
        self.start = start
        self.totals = totals
    }
}

/// The app's question to the extension: a plan's usage for the hours that start in `[from, to)`.
public struct HistoryRequest: Codable, Hashable, Sendable {
    public let planID: UUID
    public let from: Date
    public let to: Date

    public init(planID: UUID, from: Date, to: Date) {
        self.planID = planID
        self.from = from
        self.to = to
    }
}

/// The extension's answer: what it saved for the request's plan and range.
public struct UsageHistory: Codable, Equatable, Sendable {
    /// Hours with saved usage, in order. An hour with nothing saved is left out.
    public let hours: [HourUsage]
    /// The range summed per app, largest first, the key's description breaking a tie.
    public let apps: [AppUsage]
    /// The plan's earliest saved hour, whatever the range. Nil when nothing was ever saved for it.
    public let firstHour: Date?

    public init(hours: [HourUsage], apps: [AppUsage], firstHour: Date?) {
        self.hours = hours
        self.apps = apps
        self.firstHour = firstHour
    }
}
