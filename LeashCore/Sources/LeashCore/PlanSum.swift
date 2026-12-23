import Foundation

/// What the fields of a plan come to: what is left, for how many days, and how much that is a day.
public struct PlanSum: Equatable, Sendable {
    /// Before today's data.
    public let left: Bytes
    /// Today included.
    public let days: Int
    public let perDay: Bytes

    init(left: Bytes, days: Int, perDay: Bytes) {
        self.left = left
        self.days = days
        self.perDay = perDay
    }

    init(plan: Plan, usedBeforeToday: Bytes, on now: Date, calendar: Calendar) {
        self.init(
            left: max(0, plan.size.saturatingAdd(-usedBeforeToday)), days: plan.daysLeft(on: now, calendar: calendar),
            perDay: plan.dailyAllowance(usedBeforeToday: usedBeforeToday, on: now, calendar: calendar))
    }

    /// The colour of a day with this much data.
    public var mood: DayMood { perDay > 0 ? .room : .spent }

    /// "a day, for 13 days", after the figure of one day.
    public func perDayLine(_ wording: Wording) -> String { "a day, for \(wording.dayCount(days))" }

    /// "13 GB left for 13 days"
    public func leftLine(_ wording: Wording) -> String {
        "\(wording.bytes(left, rounding: .down)) left for \(wording.dayCount(days))"
    }

    /// "13 GB left for 13 days. About 1 GB a day."
    public func sentence(_ wording: Wording) -> String {
        "\(leftLine(wording)). About \(wording.bytes(perDay, rounding: .down)) a day."
    }
}
