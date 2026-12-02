import Foundation

extension Calendar {
    /// The calendar for every plan day, the same in the app and the extension whatever calendar the user reads.
    public static var leash: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .autoupdatingCurrent
        return calendar
    }
}
