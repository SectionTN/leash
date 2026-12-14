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

    @Test(arguments: [
        ("2026-04-05", "2026-04-04 14:30", "01:30:00+10:30"),
        ("2026-10-04", "2026-10-03 15:00", "02:30:00+11:00"),
    ])
    func distinctHoursSavedByAnOlderFilterStaySeparate(date: String, oldUTC: String, clock: String) throws {
        let local = calendar("Australia/Lord_Howe")
        let interval = try #require(local.dateInterval(of: .day, for: day(date, local)))
        let request = HistoryRequest(planID: plan.id, from: interval.start, to: interval.end)
        let first = day("\(date) 01:00", local)
        let old = day(oldUTC, calendar("UTC"))
        let change = old.addingTimeInterval(1800)
        let saved = [
            HourUsage(start: first, totals: UsageTotals(bytesIn: 11, bytesOut: 2)),
            HourUsage(start: old, totals: UsageTotals(bytesIn: 25, bytesOut: 3)),
            HourUsage(start: change, totals: UsageTotals(bytesIn: 7, bytesOut: 1)),
        ]
        let history = UsageHistory(hours: saved, apps: [], firstHour: first)
        let series = HourlyHistory(request: request, history: history, now: interval.end, calendar: local)
        #expect(series.nearest(to: first)?.totals.total == 13)
        #expect(series.csv.contains("\(date)T\(clock),32,4,36\r\n"))
        #expect(series.hours.map(\.totals.total).reduce(0, +) == 49)
    }

    @Test func aPartialHourEndsAtTheNextLocalHour() {
        let local = calendar("Australia/Lord_Howe")
        let from = day("2026-10-04", local)
        let request = HistoryRequest(planID: plan.id, from: from, to: day("2026-10-05", local))
        let empty = UsageHistory(hours: [], apps: [], firstHour: nil)
        let partial = day("2026-10-04 02:30", local)
        let next = day("2026-10-04 03:00", local)
        let live = HourlyHistory(request: request, history: empty, now: partial, calendar: local)
        #expect(live.hours.map(\.start) == [from, day("2026-10-04 01:00", local), partial])
        let series = HourlyHistory(request: request, history: empty, now: request.to, calendar: local)
        #expect(series.nearest(to: partial.addingTimeInterval(899))?.start == partial)
        #expect(series.nearest(to: partial.addingTimeInterval(901))?.start == next)
        #expect(series.nearest(to: next.addingTimeInterval(15 * 60))?.start == next)
        #expect(series.nearest(to: partial, offsetBy: 1)?.start == next)
        #expect(series.nearest(to: next, offsetBy: -1)?.start == partial)
        #expect(series.nearest(to: from, offsetBy: -1) == series.hours.first)
        #expect(series.nearest(to: request.to, offsetBy: 1) == series.hours.last)
    }

    @Test func aChangeInsideAnHourLeavesTwoShortBarsAndKeepsTheLastDay() throws {
        let local = calendar("Pacific/Chatham")
        let change = day("2026-09-26 14:00", calendar("UTC"))
        let before = try #require(local.usageHour(containing: change.addingTimeInterval(-1)))
        let after = try #require(local.usageHour(containing: change))
        #expect(before.end == change)
        #expect(after.start == change)
        #expect(before.duration == 45 * 60)
        #expect(after.duration == 15 * 60)

        let start = day("2026-01-01", local)
        let end = try #require(local.date(byAdding: .day, value: UsageLedger.retentionDays, to: start))
        let request = HistoryRequest(planID: plan.id, from: start, to: end)
        let history = HourlyHistory(
            request: request, history: UsageHistory(hours: [], apps: [], firstHour: nil), now: end, calendar: local)
        #expect(history.hours.last?.start == end.addingTimeInterval(-3600))
        #expect(history.nearest(to: change, offsetBy: -1)?.start == before.start)
        #expect(history.nearest(to: change, offsetBy: 1)?.start == after.end)
    }

    @Test func aYearOfEmptyHoursIsBoundedAndSearchable() {
        let history = range("2026-01-01", "2027-01-01", now: "2027-01-03")
        #expect(history.hours.count == 365 * 24)
        #expect(history.nearest(to: day("2026-12-01 01:29", cal))?.start == day("2026-12-01 01:00", cal))
        #expect(history.nearest(to: day("2026-12-01 01:41", cal))?.start == day("2026-12-01 02:00", cal))
    }
}
