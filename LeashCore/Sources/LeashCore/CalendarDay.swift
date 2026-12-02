import Foundation

/// A day on the calendar, the same in every time zone.
public struct CalendarDay: Codable, Hashable, Sendable {
    public let year: Int
    public let month: Int
    public let day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    /// The day that holds `date` in `calendar`'s time zone, as a Gregorian date.
    public init(_ date: Date, calendar: Calendar) {
        let parts = Self.gregorian(in: calendar).dateComponents([.year, .month, .day], from: date)
        self.init(year: parts.year ?? 1970, month: parts.month ?? 1, day: parts.day ?? 1)
    }

    /// The first moment of this day in `calendar`'s time zone.
    public func start(in calendar: Calendar) -> Date {
        let gregorian = Self.gregorian(in: calendar)
        let date = gregorian.date(from: DateComponents(year: year, month: month, day: day))
        return gregorian.startOfDay(for: date ?? Date(timeIntervalSince1970: 0))
    }

    /// The app and the extension may read different calendars, so a stored day is always Gregorian.
    private static func gregorian(in calendar: Calendar) -> Calendar {
        guard calendar.identifier != .gregorian else { return calendar }
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        return gregorian
    }
}
