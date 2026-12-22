import Foundation

public enum DayClock {
    /// How far the day has gone, from 0 at its start to 1 at its end. A day with a clock change is 23 or 25 hours long.
    public static func fraction(of now: Date, calendar: Calendar) -> Double {
        guard let day = calendar.dateInterval(of: .day, for: now), day.duration > 0 else { return 0 }
        return min(1, max(0, now.timeIntervalSince(day.start) / day.duration))
    }
}
