import Foundation

/// Writes figures, times and days the way this Mac is set, for the sentences the app shows.
public struct Wording: Sendable {
    public var locale: Locale
    public var timeZone: TimeZone

    public init(locale: Locale, timeZone: TimeZone) {
        self.locale = locale
        self.timeZone = timeZone
    }

    /// Byte figures spell their units out, as VoiceOver reads them.
    public private(set) var unitsInFull = false

    public static var current: Wording { Wording(locale: .autoupdatingCurrent, timeZone: .autoupdatingCurrent) }

    /// The same sentences for an accessibility label.
    public var forVoiceOver: Wording {
        var voice = self
        voice.unitsInFull = true
        return voice
    }

    public func bytes(_ count: Bytes, rounding: FloatingPointRoundingRule = .toNearestOrAwayFromZero) -> String {
        unitsInFull
            ? ByteText.spoken(count, rounding: rounding, locale: locale)
            : ByteText.short(count, rounding: rounding, locale: locale)
    }

    public func spoken(_ count: Bytes, rounding: FloatingPointRoundingRule = .toNearestOrAwayFromZero) -> String {
        ByteText.spoken(count, rounding: rounding, locale: locale)
    }

    /// A clock time, never a "5 min ago".
    public func time(_ date: Date) -> String {
        date.formatted(
            Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, calendar: calendar, timeZone: timeZone))
    }

    /// The two local hours when the clock goes back need different labels.
    public func timeWithOffset(_ date: Date) -> String {
        let minutes = timeZone.secondsFromGMT(for: date) / 60
        let offset = String(format: "%02d:%02d", abs(minutes) / 60, abs(minutes) % 60)
        return "\(time(date)) UTC\(minutes < 0 ? "-" : "+")\(offset)"
    }

    /// A day and short month, such as 14 Dec, in the calendar the user reads.
    public func day(_ day: CalendarDay) -> String {
        var shown = locale.calendar
        shown.timeZone = timeZone
        return day.start(in: calendar).formatted(
            Date.FormatStyle(locale: locale, calendar: shown, timeZone: timeZone).day().month(.abbreviated))
    }

    /// The Settings note on units, with 1,000 grouped the way this Mac writes numbers.
    public var unitsNote: String {
        "Leash counts like your carrier does: 1 GB is \(1_000.formatted(.number.locale(locale))) MB."
    }

    public func dayCount(_ count: Int) -> String {
        count == 1 ? "1 day" : "\(count) days"
    }

    /// The setup form's line under the plan fields.
    public func setupSumLine(left: Bytes, days: Int, perDay: Bytes) -> String {
        "\(bytes(left, rounding: .down)) left for \(dayCount(days)). About \(bytes(perDay, rounding: .down)) a day."
    }

    /// "30 GB · renews 14 Dec", for a plan in a list of plans.
    public func planLine(_ plan: Plan, on now: Date) -> String {
        "\(bytes(plan.size)) · renews \(renewalDay(plan, on: now))"
    }

    /// "Renews 14 Dec", where the figures of the period can't be shown.
    public func renewalLine(_ plan: Plan, on now: Date) -> String {
        "Renews \(renewalDay(plan, on: now))"
    }

    /// "14 Dec", the day after the last day of the period that holds `now`.
    public func renewalDay(_ plan: Plan, on now: Date) -> String {
        day(CalendarDay(plan.period(containing: now, calendar: calendar).end, calendar: calendar))
    }

    /// "30 GB every 30 days · Wi‑Fi", the plan in one line. A network macOS gives no type for isn't named.
    public func planSummary(_ plan: Plan) -> String {
        let every = plan.periodDays == 1 ? "every day" : "every \(dayCount(plan.periodDays))"
        let kinds: [InterfaceType] = [.wifi, .wired, .cellular]
        let networks = kinds.filter { kind in plan.networks.contains { $0.interfaceType == kind } }.map(\.displayName)
        return (["\(bytes(plan.size)) \(every)"] + (networks.isEmpty ? [] : [networks.joined(separator: ", ")]))
            .joined(separator: " · ")
    }

    /// What is used, beside its limit. While some is left it never reads as the whole: 1.96 of 2 GB reads 1.9 GB.
    public func usedFigure(_ used: Bytes, of limit: Bytes) -> String {
        let nearest = bytes(used)
        return used < limit && nearest == bytes(limit) ? bytes(used, rounding: .down) : nearest
    }

    /// "600 MB of 1 GB"
    public func used(_ used: Bytes, of limit: Bytes) -> String {
        "\(usedFigure(used, of: limit)) of \(bytes(limit))"
    }

    /// "Add 200 MB", the button that adds data for today.
    public func addData(_ amount: Bytes) -> String {
        "Add \(bytes(amount))"
    }

    /// "Paused until 15:10", or until the user turns Leash back on.
    public func pauseTitle(_ pause: Pause) -> String {
        pause.until.map { "Paused until \(time($0))" } ?? "Paused until you turn it on"
    }

    /// Turns a visible line's "·" parts into spoken sentences: "Blocked · tried at 14:31" reads "Blocked. Tried at 14:31."
    func sentences(_ parts: [String]) -> String {
        parts.flatMap { $0.components(separatedBy: " · ") }
            .map { $0.prefix(1).uppercased(with: locale) + $0.dropFirst() + "." }
            .joined(separator: " ")
    }

    /// The calendar plan days are worked out in, in this wording's time zone.
    var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        calendar.timeZone = timeZone
        return calendar
    }
}
