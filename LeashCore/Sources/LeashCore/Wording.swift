import Foundation

/// Writes figures, times and days the way this Mac is set, for the sentences the app shows.
public struct Wording: Sendable {
    public var locale: Locale
    public var timeZone: TimeZone

    public init(locale: Locale, timeZone: TimeZone) {
        self.locale = locale
        self.timeZone = timeZone
    }

    public static var current: Wording { Wording(locale: .autoupdatingCurrent, timeZone: .autoupdatingCurrent) }

    public func bytes(_ count: Bytes, rounding: FloatingPointRoundingRule = .toNearestOrAwayFromZero) -> String {
        ByteText.short(count, rounding: rounding, locale: locale)
    }

    public func spoken(_ count: Bytes, rounding: FloatingPointRoundingRule = .toNearestOrAwayFromZero) -> String {
        ByteText.spoken(count, rounding: rounding, locale: locale)
    }

    /// A clock time, never a "5 min ago".
    public func time(_ date: Date) -> String {
        date.formatted(
            Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, calendar: calendar, timeZone: timeZone))
    }

    /// A day and short month, such as 14 Dec.
    public func day(_ day: CalendarDay) -> String {
        day.start(in: calendar).formatted(
            Date.FormatStyle(locale: locale, calendar: calendar, timeZone: timeZone).day().month(.abbreviated))
    }

    public func dayCount(_ count: Int) -> String {
        count == 1 ? "1 day" : "\(count) days"
    }

    /// The setup form's line under the plan fields.
    public func setupSumLine(left: Bytes, days: Int, perDay: Bytes) -> String {
        "\(bytes(left, rounding: .down)) left for \(dayCount(days)). About \(bytes(perDay, rounding: .down)) a day."
    }

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        calendar.timeZone = timeZone
        return calendar
    }
}
