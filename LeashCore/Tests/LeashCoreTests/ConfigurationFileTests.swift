import Foundation
import Testing

@testable import LeashCore

struct ConfigurationFileTests {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    var file: ConfigurationFile { ConfigurationFile(url: folder.appendingPathComponent("configuration.json")) }

    init() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    let saved: FilterConfiguration = {
        let plan = Plan(
            name: "Home 4G", size: 30 * .gigabyte, periodDays: 30, startDay: CalendarDay(year: 2026, month: 11, day: 16)
        )
        return FilterConfiguration(
            plans: [plan], rules: [plan.id: [.named("curl"): AppRule(state: .blocked)]], topUps: [],
            countLocalTraffic: false)
    }()

    @Test func missingFileIsAFreshStart() throws {
        #expect(try file.load() == .empty)
    }

    @Test func savedConfigurationLoadsBack() throws {
        try file.save(saved)
        #expect(try file.load() == saved)
    }

    @Test func aNewPlanKeepsItsStartingUsageBeforeTheFirstFilterReply() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let calendar = Calendar.leash
        let now = day("2026-12-15 12:00", calendar)
        var draft = PlanDraft(plan: saved.plans[0], locale: Locale(identifier: "fr_FR"))
        draft.startDate = day("2026-11-14", calendar)
        draft.setUsedText("17,5", at: now)
        draft.newApps = .allowAndCount
        let network = SampleDay().network
        let added = try #require(draft.newPlan(on: network, at: now))
        var configuration = saved
        configuration.plans.append(added)
        try file.save(configuration)

        let reloaded = try file.load()
        let plan = try #require(reloaded.plans.last)
        #expect(plan.id != saved.plans[0].id)
        #expect(plan.networks == [network])
        #expect(plan.newApps == .allowAndCount)
        #expect(plan.correction?.periodStart == calendarDay("2026-12-14"))
        let period = plan.period(containing: now, calendar: calendar)
        let traffic = UsageTotals(bytesIn: 240 * .megabyte, bytesOut: 10 * .megabyte)
        let measured = PlanDay(
            plan: plan, day: CalendarDay(now, calendar: calendar), countedBeforeToday: 0, todayPerApp: [.other: traffic]
        )
        #expect(measured.usedBeforeToday(calendar: calendar) + measured.today.total.total == 17_750 * .megabyte)
        let history = PlanHistory(
            plan: plan, period: period,
            history: UsageHistory(hours: [HourUsage(start: now, totals: traffic)], apps: [], firstHour: now),
            snapshot: nil, now: now, calendar: calendar)
        #expect(history.used == 17_750 * .megabyte)
        #expect(measured.moved(to: period.end, calendar: calendar).usedBeforeToday(calendar: calendar) == 0)
    }

    @Test func unreadableFileThrowsInsteadOfLoadingEmpty() throws {
        try Data("{\"plans\":".utf8).write(to: file.url)
        #expect(throws: (any Error).self) { try file.load() }
    }

    @Test func settingAsideKeepsTheBytesAndFreesThePath() throws {
        let bytes = Data("{\"plans\":".utf8)
        try bytes.write(to: file.url)
        let aside = try file.setAside(at: Date(timeIntervalSince1970: 1_800_000_000))
        #expect(aside.lastPathComponent == "configuration-unreadable-1800000000.json")
        #expect(try Data(contentsOf: aside) == bytes)
        #expect(try file.load() == .empty)
    }
}
