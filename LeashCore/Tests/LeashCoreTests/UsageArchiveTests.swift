import Foundation
import Testing

@testable import LeashCore

struct UsageArchiveTests {
    let cal = calendar("Europe/Paris")
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    var url: URL { folder.appendingPathComponent("usage.sqlite") }
    let safari = AppKey.signed(team: "apple", identifier: "com.apple.Safari")
    let plan = Plan(
        name: "iPhone hotspot", size: 30 * .gigabyte, periodDays: 30,
        startDay: CalendarDay(year: 2026, month: 11, day: 14))

    init() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    func record(_ archive: UsageArchive, _ bytes: Bytes, at text: String) {
        archive.record(
            [safari: UsageTotals(bytesIn: bytes, bytesOut: 0)], planID: plan.id, at: day(text, cal), calendar: cal)
    }

    func planDay(_ archive: UsageArchive, at text: String) throws -> PlanDay {
        try archive.planDay(for: plan, at: day(text, cal), calendar: cal)
    }

    @Test func pruningDropsUnsavedHoursToo() throws {
        let archive = UsageArchive(url: url)
        record(archive, 100 * .megabyte, at: "2026-12-01 10:00")
        record(archive, 7 * .megabyte, at: "2026-12-02 10:00")
        archive.prune(before: day("2026-12-02 00:00", cal))
        #expect(try planDay(archive, at: "2026-12-01 10:30").today.total.total == 0)
        archive.flush()
        let restarted = UsageArchive(url: url)
        #expect(try planDay(restarted, at: "2026-12-01 10:30").today.total.total == 0)
        #expect(try planDay(restarted, at: "2026-12-02 10:30").today.total.total == 7 * .megabyte)
    }

    @Test func savedHistoryIsReadyOnlyForPlansWhoseWritesHaveFinished() throws {
        let archive = UsageArchive(url: url)
        let second = UUID()
        archive.record([:], planID: second, at: day("2026-12-01 09:00", cal), calendar: cal)
        #expect(archive.historyStatus.unsavedPlans.isEmpty)
        record(archive, 10, at: "2026-12-01 10:00")
        #expect(archive.withStore { _ in archive.historyStatus.unsavedPlans } == [plan.id])
        archive.record(
            [safari: UsageTotals(bytesIn: 20, bytesOut: 0)], planID: second,
            at: day("2026-12-02 09:00", cal), calendar: cal)
        #expect(archive.historyStatus.unsavedPlans == [plan.id, second])
        archive.prune(before: day("2026-12-02 00:00", cal))
        #expect(archive.historyStatus.unsavedPlans == [second])
        archive.flush()
        #expect(archive.historyStatus.unsavedPlans.isEmpty)
    }

    @Test func aCorrectionForAFutureStartMatchesTheLiveCountOnRejoining() throws {
        let archive = UsageArchive(url: url)
        record(archive, 700 * .megabyte, at: "2026-11-30 10:00")
        record(archive, 600 * .megabyte, at: "2026-12-01 09:00")
        let now = day("2026-12-01 14:36", cal)
        let edited = plan.edited(
            name: plan.name, size: plan.size, periodDays: 30, startDay: calendarDay("2026-12-02"),
            on: now, calendar: cal)
        var snapshot = SampleDay().snapshot
        snapshot.historyStatus = archive.historyStatus
        #expect(PeriodSource(plan: edited, snapshot: snapshot, now: now, calendar: cal) == .saving)
        archive.flush()
        snapshot.historyStatus = archive.historyStatus
        guard case .history(let query) = PeriodSource(plan: edited, snapshot: snapshot, now: now, calendar: cal) else {
            Issue.record("The saved hours should be available")
            return
        }
        let reader = UsageReader(url: url)
        let reading = query.read(try reader.history(query.request))
        #expect(reading.used(for: edited) == 600 * .megabyte)
        let revised = try #require(
            reading.correcting(edited, to: .gigabyte, snapshot: snapshot, now: now, calendar: cal))
        let live = try UsageArchive(url: url).planDay(for: revised, at: now, calendar: cal)
        #expect(live.usedBeforeToday(calendar: cal) + live.today.total.total == .gigabyte)
        let request = HistoryPosition().request(plan: revised, now: now, calendar: cal)
        let history = PlanHistory(
            plan: revised, period: revised.period(containing: now, calendar: cal),
            history: try reader.history(request), snapshot: nil, now: now, calendar: cal)
        #expect(history.used == .gigabyte)
        #expect(history.days.last?.bytes == 600 * .megabyte)
    }

    @Test func aCorrectionOnALongDaySurvivesAStoreRestart() throws {
        let archive = UsageArchive(url: url)
        let now = day("2026-10-25 23:45", cal)
        let edited = plan.edited(
            name: plan.name, size: plan.size, periodDays: 30, startDay: calendarDay("2026-10-10"),
            on: now, calendar: cal)
        record(archive, 3 * .gigabyte, at: "2026-10-24 23:00")
        record(archive, 600 * .megabyte, at: "2026-10-25 23:00")
        archive.flush()
        var snapshot = SampleDay().snapshot
        snapshot.historyStatus = archive.historyStatus
        let reply = try JSONDecoder.leash.decode(FilterSnapshot.self, from: JSONEncoder.leash.encode(snapshot))
        guard case .history(let query) = PeriodSource(plan: edited, snapshot: reply, now: now, calendar: cal) else {
            Issue.record("The saved hours should be available")
            return
        }
        let reading = query.read(try UsageReader(url: url).history(query.request))
        #expect(reading.used(for: edited) == 3_600 * .megabyte)
        let revised = try #require(
            reading.correcting(edited, to: 2 * .gigabyte, snapshot: reply, now: now, calendar: cal))
        let restarted = UsageArchive(url: url)
        snapshot.historyStatus = restarted.historyStatus
        #expect(reading.correcting(edited, to: 0, snapshot: snapshot, now: now, calendar: cal) == nil)
        let tomorrow = try restarted.planDay(for: revised, at: day("2026-10-26 00:05", cal), calendar: cal)
        #expect(tomorrow.usedBeforeToday(calendar: cal) == 2 * .gigabyte)
        #expect(tomorrow.today.total == .zero)
    }

    @Test func aBriefConnectionBetweenPollsInvalidatesOnlyThatPlansReading() throws {
        let archive = UsageArchive(url: url)
        let now = day("2026-12-01 14:36", cal)
        var snapshot = SampleDay().snapshot
        func source() -> PeriodSource {
            snapshot.historyStatus = archive.historyStatus
            return PeriodSource(plan: plan, snapshot: snapshot, now: now, calendar: cal)
        }
        let first = source()
        guard case .history(let query) = first else {
            Issue.record("The saved hours should be available")
            return
        }
        let reading = query.read(try UsageReader(url: url).history(query.request))
        archive.record([safari: UsageTotals(bytesIn: 20, bytesOut: 0)], planID: UUID(), at: now, calendar: cal)
        archive.flush()
        #expect(source() == first)
        record(archive, 600 * .megabyte, at: "2026-12-01 14:36")
        archive.flush()
        #expect(source() != first)
        #expect(reading.correcting(plan, to: .gigabyte, snapshot: snapshot, now: now, calendar: cal) == nil)
    }

    @Test func unsavedBytesCountBeforeTheFlush() throws {
        let archive = UsageArchive(url: url)
        record(archive, 100 * .megabyte, at: "2026-12-01 10:00")
        #expect(try planDay(archive, at: "2026-12-01 10:01").today.total.total == 100 * .megabyte)
    }

    @Test func aFlushNeverCountsTwice() throws {
        let archive = UsageArchive(url: url)
        record(archive, 100 * .megabyte, at: "2026-12-01 10:00")
        archive.flush()
        record(archive, 50 * .megabyte, at: "2026-12-01 10:00")
        #expect(try planDay(archive, at: "2026-12-01 10:01").today.total.total == 150 * .megabyte)
    }

    @Test func aRestartKeepsFlushedUsage() throws {
        let first = UsageArchive(url: url)
        record(first, 3 * .gigabyte, at: "2026-11-20 12:00")
        record(first, 600 * .megabyte, at: "2026-12-01 09:00")
        first.flush()
        let restarted = try planDay(UsageArchive(url: url), at: "2026-12-01 14:36")
        #expect(restarted.countedBeforeToday == 3 * .gigabyte)
        #expect(restarted.today.total.total == 600 * .megabyte)
    }

    @Test func aRestartAfterMidnightMovesYesterdayIntoThePeriod() throws {
        let first = UsageArchive(url: url)
        record(first, 400 * .megabyte, at: "2026-11-30 23:30")
        record(first, 100 * .megabyte, at: "2026-12-01 00:30")
        first.flush()
        let restarted = try planDay(UsageArchive(url: url), at: "2026-12-01 10:00")
        #expect(restarted.countedBeforeToday == 400 * .megabyte)
        #expect(restarted.today.total.total == 100 * .megabyte)
    }

    @Test func aRenewalStartsTheCountAgain() throws {
        let first = UsageArchive(url: url)
        record(first, 1 * .gigabyte, at: "2026-12-13 20:00")
        first.flush()
        let renewed = try planDay(UsageArchive(url: url), at: "2026-12-14 08:00")
        #expect(renewed.countedBeforeToday == 0)
        #expect(renewed.today.total == .zero)
    }

    @Test func aFailedFlushKeepsTheBytes() throws {
        let archive = UsageArchive(store: try UsageStore(url: url))
        try archive.withStore { try $0?.execute("PRAGMA query_only = 1") }
        record(archive, 100 * .megabyte, at: "2026-12-01 10:00")
        archive.flush()
        #expect(archive.health == .failing)
        #expect(archive.historyStatus.unsavedPlans == [plan.id])
        #expect(try planDay(archive, at: "2026-12-01 10:01").today.total.total == 100 * .megabyte)
        try archive.withStore { try $0?.execute("PRAGMA query_only = 0") }
        archive.flush()
        #expect(archive.health == .saved)
        #expect(archive.historyStatus.unsavedPlans.isEmpty)
        #expect(try planDay(archive, at: "2026-12-01 10:01").today.total.total == 100 * .megabyte)
    }

    @Test func anUnreadableFileIsSetAside() throws {
        try Data("not a database, just some text that is long enough to have a header".utf8).write(to: url)
        let archive = UsageArchive(url: url)
        #expect(archive.health == .saved)
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        #expect(names.contains { $0.hasPrefix("usage-unreadable-") })
    }

    @Test func noFolderMeansMemoryOnly() throws {
        let archive = UsageArchive(url: URL(fileURLWithPath: "/dev/null/usage.sqlite"))
        #expect(archive.health == .failing)
        record(archive, 100 * .megabyte, at: "2026-12-01 10:00")
        archive.flush()
        #expect(try planDay(archive, at: "2026-12-01 10:01").today.total.total == 100 * .megabyte)
    }

    @Test func recordsDuringFlushesSumExactly() async throws {
        let archive = UsageArchive(url: url)
        let (app, planID, at, cal) = (safari, plan.id, day("2026-12-01 10:00", cal), cal)
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<8 {
                group.addTask {
                    for _ in 0..<1_000 {
                        archive.record(
                            [app: UsageTotals(bytesIn: 1_000, bytesOut: 0)], planID: planID, at: at, calendar: cal)
                    }
                }
            }
            group.addTask {
                for _ in 0..<50 { archive.flush() }
            }
        }
        archive.flush()
        #expect(try planDay(archive, at: "2026-12-01 10:01").today.total.total == 8_000_000)
    }

    @Test func aNewerDatabaseIsLeftAlone() throws {
        do {
            let newer = try UsageStore(url: url)
            try newer.execute("PRAGMA user_version = 2")
        }
        let archive = UsageArchive(url: url)
        #expect(archive.health == .failing)
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        #expect(!names.contains { $0.hasPrefix("usage-unreadable-") })
        #expect(throws: UsageStoreError.newerSchema(2)) { try UsageStore(url: url) }
    }

    @Test func aFileThatCannotOpenIsNotSetAside() throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        let archive = UsageArchive(url: url)
        #expect(archive.health == .failing)
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        #expect(!names.contains { $0.hasPrefix("usage-unreadable-") })
    }

    @Test func aFailedReadKeepsHealthFailingUntilAReadWorks() throws {
        let archive = UsageArchive(store: try UsageStore(url: url))
        try archive.withStore { try $0?.execute("ALTER TABLE usage RENAME TO hidden") }
        #expect(throws: UsageStoreError.self) { try planDay(archive, at: "2026-12-01 10:01") }
        #expect(archive.health == .failing)
        try archive.withStore { try $0?.execute("ALTER TABLE hidden RENAME TO usage") }
        record(archive, 1 * .megabyte, at: "2026-12-01 10:00")
        archive.flush()
        #expect(archive.health == .failing)
        #expect(try planDay(archive, at: "2026-12-01 10:01").today.total.total == 1 * .megabyte)
        #expect(archive.health == .saved)
    }
}
