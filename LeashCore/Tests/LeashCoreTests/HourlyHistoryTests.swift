import Foundation
import Testing

@testable import LeashCore

struct HourlyHistoryTests {
    let cal = calendar("Europe/Paris")
    let plan = SampleDay().plan

    private func range(_ from: String, _ to: String, now: String, hours: [HourUsage] = []) -> HourlyHistory {
        HourlyHistory(
            request: HistoryRequest(planID: plan.id, from: day(from, cal), to: day(to, cal)),
            history: UsageHistory(hours: hours, apps: [], firstHour: hours.first?.start),
            now: day(now, cal), calendar: cal)
    }

    @Test func keepsBothRepeatedHoursAndTheirOffsets() {
        let history = range("2026-10-25", "2026-10-26", now: "2026-10-27")
        #expect(history.hours.count == 25)
        #expect(history.csv.contains("2026-10-25T02:00:00+02:00,0,0,0"))
        #expect(history.csv.contains("2026-10-25T02:00:00+01:00,0,0,0"))
        #expect(Set(history.hours.map(\.start)).count == 25)
        let wording = Wording(locale: Locale(identifier: "en_GB"), timeZone: cal.timeZone).forVoiceOver
        let labels = history.hours.map { wording.timeWithOffset($0.start) }
        #expect(Set(labels).count == 25)
        #expect(labels[2].hasSuffix("UTC+02:00"))
        #expect(labels[3].hasSuffix("UTC+01:00"))
    }

    @Test func skipsTheMissingHourAndStopsAtThePresent() {
        let history = range("2026-03-28", "2026-04-10", now: "2026-03-30 01:12")
        #expect(history.hours.count == 24 + 23 + 2)
        #expect(!history.csv.contains("2026-03-29T02:"))
        #expect(history.hours.last?.start == day("2026-03-30 01:00", cal))
        #expect(range("2026-04-01", "2026-04-30", now: "2026-03-30").hours.isEmpty)
    }

    @Test func exportsMeasuredBytesWithNoCarrierCorrectionOrFutureTraffic() {
        let data = [
            HourUsage(start: day("2026-12-01 10:00", cal), totals: UsageTotals(bytesIn: 125, bytesOut: 17)),
            HourUsage(start: day("2026-12-01 11:00", cal), totals: UsageTotals(bytesIn: 8, bytesOut: 9)),
        ]
        let history = range("2026-11-30", "2026-12-03", now: "2026-12-01 10:35", hours: data)
        let lines = history.csv.components(separatedBy: "\r\n")
        #expect(lines.first == "Hour,Download bytes,Upload bytes,Total bytes")
        #expect(lines[1] == "2026-11-30T00:00:00+01:00,0,0,0")
        #expect(lines[35] == "2026-12-01T10:00:00+01:00,125,17,142")
        #expect(lines.count == 37)
        #expect(history.hours.map(\.totals.total).reduce(0, +) == 142)
    }

    @Test func aYearOfEmptyHoursIsBoundedAndSearchable() {
        let history = range("2026-01-01", "2027-01-01", now: "2027-01-03")
        #expect(history.hours.count == 365 * 24)
        #expect(history.nearest(to: day("2026-12-01 01:29", cal))?.start == day("2026-12-01 01:00", cal))
        #expect(history.nearest(to: day("2026-12-01 01:41", cal))?.start == day("2026-12-01 02:00", cal))
    }
}
