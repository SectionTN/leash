import Foundation
import Testing

@testable import LeashCore

struct DayClockTests {
    let paris = calendar("Europe/Paris")

    @Test func aPlainDayRunsFromMidnightToMidnight() {
        let utc = calendar("UTC")
        #expect(DayClock.fraction(of: day("2026-12-01 00:00", utc), calendar: utc) == 0)
        #expect(DayClock.fraction(of: day("2026-12-01 12:00", utc), calendar: utc) == 0.5)
        #expect(DayClock.fraction(of: day("2026-12-01 18:00", utc), calendar: utc) == 0.75)
        #expect(DayClock.fraction(of: day("2026-12-02 00:00", utc), calendar: utc) == 0)
    }

    @Test func aDayWithAClockChangeIsMeasuredByItsOwnLength() {
        // Noon comes 11 hours into the 23 hour day and 13 hours into the 25 hour day.
        #expect(DayClock.fraction(of: day("2026-03-29 12:00", paris), calendar: paris) == 11.0 / 23)
        #expect(DayClock.fraction(of: day("2026-10-25 12:00", paris), calendar: paris) == 13.0 / 25)
        #expect(DayClock.fraction(of: day("2026-03-29 00:00", paris), calendar: paris) == 0)
        #expect(DayClock.fraction(of: day("2026-10-25 00:00", paris), calendar: paris) == 0)
    }

    /// Cairo's clock goes forward at midnight, so that day starts at 01:00.
    @Test(arguments: [("Europe/Paris", "2026-03-29"), ("Europe/Paris", "2026-10-25"), ("Africa/Cairo", "2026-04-24")])
    func theClockOnlyMovesForwardInsideTheDay(zone: String, date: String) throws {
        let calendar = calendar(zone)
        let range = try #require(calendar.dateInterval(of: .day, for: day("\(date) 12:00", calendar)))
        #expect(range.duration != 86_400)
        let fractions = stride(from: 0, to: range.duration, by: 600).map {
            DayClock.fraction(of: range.start.addingTimeInterval($0), calendar: calendar)
        }
        #expect(fractions.first == 0)
        #expect(fractions.allSatisfy { (0...1).contains($0) })
        #expect(zip(fractions, fractions.dropFirst()).allSatisfy { $0 < $1 })
    }
}
