import Foundation

extension Calendar {
    /// The calendar for every plan day, the same in the app and the extension whatever calendar the user reads.
    public static var leash: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .autoupdatingCurrent
        return calendar
    }

    /// Keep each usage interval within one local clock hour and one UTC offset.
    public func usageHour(containing date: Date) -> DateInterval? {
        guard let hour = dateInterval(of: .hour, for: date) else { return nil }
        let zone = timeZone
        guard zone.secondsFromGMT(for: hour.start) != zone.secondsFromGMT(for: hour.end),
            let change = zone.nextDaylightSavingTimeTransition(after: hour.start), change < hour.end
        else { return hour }
        if date < change { return DateInterval(start: hour.start, end: change) }
        return DateInterval(start: change, end: hour.end)
    }
}
