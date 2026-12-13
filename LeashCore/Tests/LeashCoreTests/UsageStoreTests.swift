import Foundation
import Testing

@testable import LeashCore

struct UsageStoreTests {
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

    @Test func addedEntriesSumPerPlanAndRange() throws {
        let store = try UsageStore(url: url)
        try store.add([
            entry(safari, "2026-12-01 09:00", 100, 10), entry(safari, "2026-12-01 10:00", 50, 5),
            entry(mail, "2026-12-01 10:00", 7, 0), entry(mail, "2026-12-01 10:00", 999, 0, plan: planB),
        ])
        let wholeDay = try store.totals(planID: planA, from: day("2026-12-01", cal), to: day("2026-12-02", cal))
        #expect(wholeDay == UsageTotals(bytesIn: 157, bytesOut: 15))
        let fromTen = try store.totals(
            planID: planA, from: day("2026-12-01 10:00", cal), to: day("2026-12-02", cal))
        #expect(fromTen == UsageTotals(bytesIn: 57, bytesOut: 5))
        let perApp = try store.perApp(planID: planA, from: day("2026-12-01", cal), to: day("2026-12-02", cal))
        #expect(
            perApp == [safari: UsageTotals(bytesIn: 150, bytesOut: 15), mail: UsageTotals(bytesIn: 7, bytesOut: 0)])
    }

    @Test func hourlySumsOnePlanInOrder() throws {
        let store = try UsageStore(url: url)
        try store.add([
            entry(safari, "2026-12-01 10:00", 50, 5), entry(safari, "2026-12-01 09:00", 100, 10),
            entry(mail, "2026-12-01 10:00", 7, 0), entry(mail, "2026-12-01 10:00", 999, 0, plan: planB),
        ])
        let hours = try store.hourly(planID: planA, from: day("2026-12-01", cal), to: day("2026-12-02", cal))
        #expect(
            hours == [
                HourUsage(start: day("2026-12-01 09:00", cal), totals: UsageTotals(bytesIn: 100, bytesOut: 10)),
                HourUsage(start: day("2026-12-01 10:00", cal), totals: UsageTotals(bytesIn: 57, bytesOut: 5)),
            ])
        #expect(try store.hourly(planID: planA, from: day("2026-12-02", cal), to: day("2026-12-03", cal)).isEmpty)
    }

    @Test func hourlyLeavesOutTheRangeEnd() throws {
        let store = try UsageStore(url: url)
        try store.add([entry(safari, "2026-12-01 09:00", 1, 0), entry(safari, "2026-12-01 10:00", 2, 0)])
        let hours = try store.hourly(
            planID: planA, from: day("2026-12-01 09:00", cal), to: day("2026-12-01 10:00", cal))
        #expect(hours.map(\.start) == [day("2026-12-01 09:00", cal)])
    }

    @Test func firstHourIsNilUntilSomethingIsSaved() throws {
        let store = try UsageStore(url: url)
        #expect(try store.firstHour(planID: planA) == nil)
        try store.add([entry(safari, "2026-12-01 10:00", 1, 0), entry(safari, "2026-11-20 08:00", 1, 0)])
        #expect(try store.firstHour(planID: planA) == day("2026-11-20 08:00", cal))
        #expect(try store.firstHour(planID: planB) == nil)
    }

    @Test func addingTheSameHourTwiceSumsIt() throws {
        let store = try UsageStore(url: url)
        try store.add([entry(safari, "2026-12-01 09:00", 100, 10)])
        try store.add([entry(safari, "2026-12-01 09:00", 20, 2)])
        let perApp = try store.perApp(planID: planA, from: day("2026-12-01", cal), to: day("2026-12-02", cal))
        #expect(perApp == [safari: UsageTotals(bytesIn: 120, bytesOut: 12)])
    }

    @Test func everyAppKeyRoundTrips() throws {
        let store = try UsageStore(url: url)
        let apps: [AppKey] = [
            .signed(team: "Q6L2SF6YDW", identifier: "com.anthropic.claude-code"), .identifier("com.apple.trustd"),
            .named("curl"), .simulator, .other,
        ]
        try store.add(apps.enumerated().map { entry($1, "2026-12-01 09:00", Bytes($0 + 1), 0) })
        let perApp = try store.perApp(planID: planA, from: day("2026-12-01", cal), to: day("2026-12-02", cal))
        #expect(perApp.count == 5)
        for (index, app) in apps.enumerated() {
            #expect(perApp[app] == UsageTotals(bytesIn: Bytes(index + 1), bytesOut: 0))
        }
    }

    @Test func dataSurvivesReopening() throws {
        try UsageStore(url: url).add([entry(safari, "2026-12-01 09:00", 100, 10)])
        let reopened = try UsageStore(url: url)
        let total = try reopened.totals(planID: planA, from: day("2026-12-01", cal), to: day("2026-12-02", cal))
        #expect(total == UsageTotals(bytesIn: 100, bytesOut: 10))
    }

    @Test func pruneDropsOnlyOlderHours() throws {
        let store = try UsageStore(url: url)
        try store.add([entry(safari, "2025-10-01 09:00", 100, 0), entry(safari, "2026-12-01 09:00", 7, 0)])
        try store.prune(before: day("2026-01-01", cal))
        let total = try store.totals(planID: planA, from: .distantPast, to: .distantFuture)
        #expect(total == UsageTotals(bytesIn: 7, bytesOut: 0))
    }

    @Test func aNewerSchemaIsRefused() throws {
        try UsageStore(url: url).execute("PRAGMA user_version = 2")
        #expect(throws: UsageStoreError.newerSchema(2)) { try UsageStore(url: url) }
    }

    @Test func aFileThatIsNotADatabaseThrows() throws {
        try Data("not a database, just some text that is long enough to have a header".utf8).write(to: url)
        #expect {
            try UsageStore(url: url)
        } throws: { error in
            guard case .sqlite = error as? UsageStoreError else { return false }
            return true
        }
    }

    @Test func aFailedWriteChangesNothing() throws {
        let store = try UsageStore(url: url)
        try store.add([entry(safari, "2026-12-01 09:00", 100, 10)])
        try store.execute("PRAGMA query_only = 1")
        #expect(throws: UsageStoreError.self) { try store.add([entry(mail, "2026-12-01 09:00", 5, 0)]) }
        let total = try store.totals(planID: planA, from: .distantPast, to: .distantFuture)
        #expect(total == UsageTotals(bytesIn: 100, bytesOut: 10))
    }

    @Test func anInMemoryStoreWorks() throws {
        let store = try UsageStore(url: nil)
        try store.add([entry(safari, "2026-12-01 09:00", 3, 4)])
        #expect(
            try store.totals(planID: planA, from: .distantPast, to: .distantFuture)
                == UsageTotals(bytesIn: 3, bytesOut: 4))
    }
}
