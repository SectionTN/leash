import Foundation
import Testing

@testable import LeashCore

struct UsageReaderTests {
    let cal = calendar("Europe/Paris")
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    var url: URL { folder.appendingPathComponent("usage.sqlite") }
    let planA = UUID()
    let planB = UUID()
    let safari = AppKey.signed(team: "apple", identifier: "com.apple.Safari")
    let mail = AppKey.signed(team: "apple", identifier: "com.apple.mail")

    init() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    func entry(_ app: AppKey, _ hour: String, _ bytesIn: Bytes, _ bytesOut: Bytes, plan: UUID? = nil) -> UsageEntry {
        UsageEntry(
            planID: plan ?? planA, app: app, hourStart: day(hour, cal),
            totals: UsageTotals(bytesIn: bytesIn, bytesOut: bytesOut))
    }

    var firstOfDecember: HistoryRequest {
        HistoryRequest(planID: planA, from: day("2026-12-01", cal), to: day("2026-12-02", cal))
    }

    @Test func aReaderSeesWhatAWriterCommitted() throws {
        let writer = try UsageStore(url: url)
        let reader = UsageReader(url: url)
        try writer.add([entry(safari, "2026-12-01 09:00", 100, 10)])
        let history = try reader.history(firstOfDecember)
        #expect(history.hours.map(\.totals) == [UsageTotals(bytesIn: 100, bytesOut: 10)])
        #expect(history.apps == [AppUsage(app: safari, totals: UsageTotals(bytesIn: 100, bytesOut: 10))])
        #expect(history.firstHour == day("2026-12-01 09:00", cal))
        try writer.add([entry(mail, "2026-12-01 10:00", 7, 0)])
        #expect(try reader.history(firstOfDecember).hours.count == 2)
    }

    @Test(arguments: [
        ("Europe/Paris", "2026-10-25", "2026-10-25 00:15", 25, "02:00:00+02:00", "02:00:00+01:00", "03:00:00+01:00"),
        (
            "Australia/Lord_Howe", "2026-04-05", "2026-04-04 14:45", 25, "01:00:00+11:00", "01:30:00+10:30",
            "02:00:00+10:30"
        ),
        (
            "Australia/Lord_Howe", "2026-10-04", "2026-10-03 15:15", 24, "01:00:00+10:30", "02:30:00+11:00",
            "03:00:00+11:00"
        ),
    ])
    func savedTrafficSurvivesClockChangesInHistoryAndCSV(
        zone: String, date: String, firstUTC: String, count: Int, first: String, second: String, third: String
    ) throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let local = calendar(zone)
        let plan = SampleDay().plan
        let selected = calendarDay(date)
        let interval = try #require(local.dateInterval(of: .day, for: selected.start(in: local)))
        let request = HistoryRequest(planID: plan.id, from: interval.start, to: interval.end)
        let start = day(firstUTC, calendar("UTC"))
        let step: TimeInterval = zone == "Europe/Paris" ? 3600 : 1800
        var ledger = UsageLedger()
        ledger.record(app: safari, planID: plan.id, bytesIn: 11, bytesOut: 2, at: start, calendar: local)
        ledger.record(
            app: mail, planID: plan.id, bytesIn: 25, bytesOut: 3, at: start.addingTimeInterval(step), calendar: local)
        ledger.record(
            app: safari, planID: plan.id, bytesIn: 47, bytesOut: 5, at: start.addingTimeInterval(2 * step),
            calendar: local)
        ledger.record(app: safari, planID: planB, bytesIn: 99, bytesOut: 9, at: start, calendar: local)
        ledger.record(app: mail, planID: plan.id, bytesIn: 88, bytesOut: 8, at: request.to, calendar: local)
        try UsageStore(url: url).add(ledger.entries)
        let reader = UsageReader(url: url)
        let answer = HistoryAnswer(to: try JSONEncoder.leash.encode(request), reading: reader.history)
        let saved = try JSONDecoder.leash.decode(UsageHistory.self, from: #require(answer.history))
        let chart = DayHistory(
            day: selected, plan: plan, history: saved, snapshot: nil, now: request.to, calendar: local)
        let export = HourlyHistory(request: request, history: saved, now: request.to, calendar: local)

        #expect(saved.apps.map(\.totals.total).reduce(0, +) == 93)
        #expect(chart.hours.map(\.totals.total).reduce(0, +) == 93)
        #expect(export.hours.count == count)
        #expect(Set(export.hours.map(\.start)).count == count)
        #expect(chart.hours.map(\.start) == export.hours.map(\.start))
        #expect(export.hours.map(\.totals.total).reduce(0, +) == 93)
        #expect(export.csv.contains("\(date)T\(first),11,2,13\r\n"))
        #expect(export.csv.contains("\(date)T\(second),25,3,28\r\n"))
        #expect(export.csv.contains("\(date)T\(third),47,5,52\r\n"))
        #expect(export.hours.allSatisfy { export.nearest(to: $0.start) == $0 })
    }

    @Test func aWriteInProgressNeitherBlocksNorShowsToTheReader() throws {
        let writer = try UsageStore(url: url)
        let reader = UsageReader(url: url)
        try writer.add([entry(safari, "2026-12-01 09:00", 100, 10)])
        try writer.execute("BEGIN IMMEDIATE; DELETE FROM usage")
        #expect(try reader.history(firstOfDecember).hours.count == 1)
        try writer.execute("COMMIT")
        #expect(try reader.history(firstOfDecember).hours.isEmpty)
    }

    @Test func appsAreSortedLargestFirstAndFirstHourIgnoresTheRange() throws {
        let writer = try UsageStore(url: url)
        try writer.add([
            entry(safari, "2026-11-20 08:00", 1, 0), entry(safari, "2026-12-01 09:00", 5, 0),
            entry(mail, "2026-12-01 09:00", 9, 0), entry(mail, "2026-12-01 11:00", 999, 0, plan: planB),
        ])
        let history = try UsageReader(url: url).history(firstOfDecember)
        #expect(history.apps.map(\.app) == [mail, safari])
        #expect(history.firstHour == day("2026-11-20 08:00", cal))
    }

    @Test func theReaderNeverWrites() throws {
        _ = try UsageStore(url: url)
        let reader = try UsageStore(readingAt: url)
        #expect(throws: UsageStoreError.self) { try reader.execute("DELETE FROM usage") }
    }

    @Test func aFileWithoutTheTableIsRefusedAndLeftAlone() throws {
        try Data().write(to: url)
        #expect(throws: UsageStoreError.noSchema) { try UsageStore(readingAt: url) }
        #expect(try Data(contentsOf: url).isEmpty)
        #expect(!FileManager.default.fileExists(atPath: url.path + "-wal"))
    }

    @Test func aNewerFileIsRefused() throws {
        try UsageStore(url: url).execute("PRAGMA user_version = 2")
        #expect(throws: UsageStoreError.newerSchema(2)) { try UsageStore(readingAt: url) }
    }

    @Test func aMissingFileIsNeverCreated() {
        #expect(throws: UsageStoreError.self) { try UsageStore(readingAt: url) }
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    @Test func aFailedReadOpensAgainOnTheNextRequest() throws {
        let reader = UsageReader(url: url)
        #expect(throws: UsageStoreError.self) { try reader.history(firstOfDecember) }
        try UsageStore(url: url).add([entry(safari, "2026-12-01 09:00", 100, 10)])
        #expect(try reader.history(firstOfDecember).hours.count == 1)
    }

    @Test func theReaderRefusesBadRanges() {
        let reader = UsageReader(url: url)
        let noon = day("2026-12-01 12:00", cal)
        let tooLong = noon.addingTimeInterval(Double(UsageLedger.retentionDays + 1) * 86_400)
        #expect(throws: UsageReaderError.badRange) {
            try reader.history(HistoryRequest(planID: planA, from: noon, to: noon))
        }
        #expect(throws: UsageReaderError.badRange) {
            try reader.history(HistoryRequest(planID: planA, from: noon, to: tooLong))
        }
        let notADate = Date(timeIntervalSinceReferenceDate: .nan)
        #expect(throws: UsageReaderError.badRange) {
            try reader.history(HistoryRequest(planID: planA, from: noon, to: notADate))
        }
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    @Test func aRangeAsLongAsTheRetentionIsServed() throws {
        _ = try UsageStore(url: url)
        let start = day("2025-11-01", cal)
        let end = start.addingTimeInterval(Double(UsageLedger.retentionDays) * 86_400 + 3_600)
        #expect(try UsageReader(url: url).history(HistoryRequest(planID: planA, from: start, to: end)).hours.isEmpty)
    }

    @Test func theLastHourIsReadableWhenTwoHoursRepeat() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let local = calendar("Antarctica/Troll")
        let start = day("2026-10-01", local)
        let end = try #require(local.date(byAdding: .day, value: UsageLedger.retentionDays, to: start))
        let last = end.addingTimeInterval(-3600)
        let totals = UsageTotals(bytesIn: 23, bytesOut: 2)
        try UsageStore(url: url).add([UsageEntry(planID: planA, app: mail, hourStart: last, totals: totals)])
        let request = HistoryRequest(planID: planA, from: start, to: end)
        let history = try UsageReader(url: url).history(request)
        let export = HourlyHistory(request: request, history: history, now: end, calendar: local)
        #expect(export.hours.last == HourUsage(start: last, totals: totals))
    }

    @Test func aReaderWithoutAFileIsUnavailable() {
        #expect(throws: UsageReaderError.unavailable) { try UsageReader(url: nil).history(firstOfDecember) }
    }

    @Test func historyRoundTripsAsJSON() throws {
        let history = UsageHistory(
            hours: [HourUsage(start: day("2026-12-01 09:00", cal), totals: UsageTotals(bytesIn: 1, bytesOut: 2))],
            apps: [AppUsage(app: safari, totals: UsageTotals(bytesIn: 1, bytesOut: 2))],
            firstHour: day("2026-11-20 08:00", cal))
        let data = try JSONEncoder.leash.encode(history)
        #expect(try JSONDecoder.leash.decode(UsageHistory.self, from: data) == history)
        let request = firstOfDecember
        #expect(try JSONDecoder.leash.decode(HistoryRequest.self, from: JSONEncoder.leash.encode(request)) == request)
    }
}
