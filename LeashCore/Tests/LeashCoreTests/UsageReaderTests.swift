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
