import Foundation

/// One of the main window's large figures: how much data is left, and the words around it.
public struct PlanFigure: Equatable, Sendable {
    public var left: Bytes
    /// What stands beside the figure, a row each.
    public var lines: [String]
    /// The numbers behind the figure. Empty when there is nothing to explain.
    public var help: String
    /// The whole figure as VoiceOver reads it, with units in full.
    public var spoken: String
}

extension PlanDigest {
    /// 400 MB beside "left of 1 GB" and "until midnight".
    public func todayFigure(_ wording: Wording) -> PlanFigure {
        PlanFigure(
            left: left, lines: leftLines(wording), help: helpTag(wording),
            spoken: [gaugeAccessibility(wording), "Resets at midnight.", note].compactMap(\.self)
                .joined(separator: " "))
    }

    /// 12.4 GB beside "left for 13 days". Nil without the period figures.
    public func periodFigure(_ wording: Wording) -> PlanFigure? {
        guard let period, let periodUsed else { return nil }
        return .period(
            periodUsed, plan: plan, start: period.start, renewal: wording.day(period.end), daysLeft: period.daysLeft,
            lines: ["left for \(wording.dayCount(period.daysLeft))"], wording: wording)
    }
}

extension PlanFigure {
    static func period(
        _ used: Bytes, plan: Plan, start: CalendarDay, renewal: String, daysLeft: Int, lines: [String],
        wording: Wording
    ) -> PlanFigure {
        let left = max(0, plan.size.saturatingAdd(-used))
        let renews = daysLeft == 1 ? "Tomorrow" : "In \(daysLeft) days, today included"
        func sentence(_ wording: Wording) -> String {
            "This period: \(wording.usedFigure(used, of: plan.size)) used of \(wording.bytes(plan.size)). "
                + "\(wording.bytes(left, rounding: .down)) left. Started \(wording.day(start)). "
                + "Renews \(renewal). \(renews)."
        }
        return PlanFigure(
            left: left, lines: lines, help: sentence(wording), spoken: sentence(wording.forVoiceOver))
    }
}
