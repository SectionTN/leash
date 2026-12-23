import Foundation
import Testing

@testable import LeashCore

struct HourLineTests {
    let sample = SampleDay()

    func line(_ from: String, _ to: String, now: String, _ calendar: Calendar, _ used: [String: Bytes] = [:])
        -> HourLine
    {
        let request = HistoryRequest(planID: sample.planID, from: day(from, calendar), to: day(to, calendar))
        let hours = used.sorted { $0.key < $1.key }.map {
            HourUsage(start: day($0.key, calendar), totals: UsageTotals(bytesIn: $0.value, bytesOut: 0))
        }
        let now = day(now, calendar)
        let history = HourlyHistory(
            request: request, history: UsageHistory(hours: hours, apps: [], firstHour: nil), now: now,
            calendar: calendar)
        return HourLine(history, now: now, calendar: calendar)
    }

    @Test func everyHourStandsInItsOwnDay() {
        let line = line("2026-11-29", "2026-12-29", now: "2026-12-01 14:36", sample.utc)
        #expect(line.points.count == 63)
        #expect(abs(line.points[0].place - 0.5 / 24) < 0.000_001)
        #expect(abs(line.points[24].place - (1 + 0.5 / 24)) < 0.000_001)
        #expect(line.today == 48)
    }

    @Test(arguments: [("2026-03-29", "2026-03-30", 23), ("2026-10-25", "2026-10-26", 25)])
    func aDayWithAClockChangeStaysInsideItsDay(from: String, next: String, count: Int) throws {
        let paris = calendar("Europe/Paris")
        let line = line(from, next, now: "2026-11-02", paris)
        #expect(line.points.count == count)
        #expect(line.today == nil)
        #expect(try #require(line.points.last).place < 1)
        #expect(zip(line.points, line.points.dropFirst()).allSatisfy { $0.place < $1.place })
    }

    @Test func aPlaceFindsItsHourAndTheTallestAroundIt() {
        let line = line(
            "2026-11-30", "2026-12-30", now: "2026-12-01 14:36", sample.utc,
            ["2026-11-30 09:00": 40, "2026-11-30 14:00": 90, "2026-12-01 03:00": 70])
        #expect(line.nearest(to: 14.4 / 24) == 14)
        #expect(line.nearest(to: -1) == 0)
        #expect(line.nearest(to: 12) == 38)
        #expect(line.most == 90)
        #expect(line.most(in: 8 / 24...12 / 24) == 40)
        #expect(line.most(in: 0...2) == 90)
        #expect(line.most(in: 3...4) == 0)
    }

    @Test func aLineWithoutHoursHasNoHourToFind() {
        let line = line("2026-12-05", "2026-12-06", now: "2026-12-01", sample.utc)
        #expect(line.points.isEmpty)
        #expect(line.nearest(to: 0.5) == nil)
        #expect(line.most == 0)
    }
}
