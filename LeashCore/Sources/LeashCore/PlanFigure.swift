import Foundation

/// One block of the main window's numbers: a figure, the line under it, and a bar when there is a share to show.
public struct PlanFigure: Equatable, Sendable {
    public var value: String
    public var caption: String
    /// How full the block's bar is, from 0 to 1. Nil for a block without a bar.
    public var fraction: Double?
    /// The whole block as VoiceOver reads it, with units in full.
    public var spoken: String
}

extension PlanDigest {
    /// "600 MB of 1 GB" over "400 MB left · resets at midnight".
    public func todayFigure(_ wording: Wording) -> PlanFigure {
        PlanFigure(
            value: wording.used(used, of: limit),
            caption: "\(wording.bytes(left, rounding: .down)) left · resets at midnight",
            fraction: share(used, of: limit), spoken: "\(gaugeAccessibility(wording)) Resets at midnight.")
    }

    /// "17.6 GB of 30 GB" over "12.4 GB left · started 14 Nov". Nil without the period figures.
    public func periodFigure(_ wording: Wording) -> PlanFigure? {
        guard let period, let periodUsed else { return nil }
        return .period(periodUsed, plan: plan, start: period.start, wording: wording)
    }
}

extension PlanFigure {
    static func period(_ periodUsed: Bytes, plan: Plan, start: CalendarDay, wording: Wording) -> PlanFigure {
        let left = max(0, plan.size.saturatingAdd(-periodUsed))
        let started = wording.day(start)
        let voice = wording.forVoiceOver
        return PlanFigure(
            value: wording.used(periodUsed, of: plan.size),
            caption: "\(wording.bytes(left, rounding: .down)) left · started \(started)",
            fraction: share(periodUsed, of: plan.size),
            spoken: "This period: \(voice.usedFigure(periodUsed, of: plan.size)) used of \(voice.bytes(plan.size)). "
                + "\(voice.bytes(left, rounding: .down)) left. Started \(started).")
    }
}

extension Wording {
    /// "14 Dec" over "In 13 days, today included", for any plan. The period's last day reads "Tomorrow".
    public func renewalFigure(_ plan: Plan, on now: Date) -> PlanFigure {
        let day = renewalDay(plan, on: now)
        let days = plan.daysLeft(on: now, calendar: calendar)
        let caption = days == 1 ? "Tomorrow" : "In \(days) days, today included"
        return PlanFigure(value: day, caption: caption, fraction: nil, spoken: "Renews \(day). \(caption).")
    }
}

/// A full bar when nothing is allowed, so a day with no data never looks empty.
private func share(_ used: Bytes, of limit: Bytes) -> Double {
    limit > 0 ? min(1, max(0, Double(used) / Double(limit))) : 1
}
