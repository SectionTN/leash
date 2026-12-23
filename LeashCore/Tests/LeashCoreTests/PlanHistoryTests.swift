import Foundation
import Testing

@testable import LeashCore

struct PlanHistoryTests {
    let sample = SampleDay()
    let w = Wording(locale: Locale(identifier: "en_GB"), timeZone: TimeZone(identifier: "UTC")!)
    var period: PlanPeriod { sample.plan.period(containing: sample.now, calendar: sample.utc) }
    /// The same plan, started a period earlier, so it has a past period.
    var older: Plan {
        Plan(
            id: sample.planID, name: "iPhone hotspot", size: 30 * .gigabyte, periodDays: 30,
            startDay: calendarDay("2026-10-15"), networks: [sample.network])
    }

    /// 1 GB at noon from 14 to 30 November, 1.4 GB on the 20th and 600 MB on the 21st: 17 GB.
    var stored: UsageHistory {
        let hours = (14...30).map { date -> HourUsage in
            let bytes: Bytes = date == 20 ? 1_400 * .megabyte : date == 21 ? 600 * .megabyte : .gigabyte
            return HourUsage(
                start: day("2026-11-\(date) 12:00", sample.utc), totals: UsageTotals(bytesIn: bytes, bytesOut: 0))
        }
        return UsageHistory(hours: hours, apps: [], firstHour: hours.first?.start)
    }

    func usage(_ app: AppKey, _ megabytes: Bytes) -> AppUsage {
        AppUsage(app: app, totals: UsageTotals(bytesIn: megabytes * .megabyte, bytesOut: 0))
    }

    func corrected(_ bytes: Bytes) -> Plan {
        Plan(
            id: sample.planID, name: "iPhone hotspot", size: 30 * .gigabyte, periodDays: 30,
            startDay: calendarDay("2026-10-15"), networks: [sample.network],
            correction: UsageCorrection(periodStart: calendarDay("2026-11-14"), bytes: bytes))
    }

    @Test func theSamplePeriodReadsLikeTheDesign() {
        let history = PlanHistory(
            plan: sample.plan, period: period, history: stored, snapshot: sample.snapshot, now: sample.now,
            calendar: sample.utc)
        #expect(history.title(w) == "14 Nov to 13 Dec")
        #expect(history.totalLine(w) == "17.6 GB of 30 GB used · 12.4 GB left · 13 days left")
        #expect(history.days.count == 18)
        #expect(history.daysToCome == 12)
        #expect(history.days.last == DayUsage(day: calendarDay("2026-12-01"), bytes: 600 * .megabyte, isToday: true))
        #expect(history.evenPace == .gigabyte)
        #expect(history.paceLine(w) == "The dashed line marks 1 GB a day · 600 MB today")
        #expect(
            history.accessibilitySummary(w)
                == "Data used per day, 14 November to 1 December. Between 600 megabytes and 1.4 gigabytes a day.")
        #expect(history.isCurrent && !history.isEmpty)
        #expect(history.correctionLine(w) == nil)
    }

    @Test func theLastDayOfAPeriodHasNoDayToCome() {
        let last = day("2026-12-13 23:59", sample.utc)
        let history = PlanHistory(
            plan: sample.plan, period: period, history: stored, snapshot: nil, now: last, calendar: sample.utc)
        #expect(history.days.count == 30)
        #expect(history.days.last?.isToday == true)
        #expect(history.daysToCome == 0)
    }

    @Test func aOneDayPlanHasOnlyToday() {
        let plan = Plan(name: "Day pass", size: .gigabyte, periodDays: 1, startDay: calendarDay("2026-11-14"))
        let history = PlanHistory(
            plan: plan, period: plan.period(containing: sample.now, calendar: sample.utc), history: stored,
            snapshot: nil, now: sample.now, calendar: sample.utc)
        #expect(history.days == [DayUsage(day: calendarDay("2026-12-01"), bytes: 0, isToday: true)])
        #expect(history.daysToCome == 0)
    }

    @Test func aCorrectionCountsOnlyInItsOwnPeriod() throws {
        let plan = corrected(2 * .gigabyte)
        let current = PlanHistory(
            plan: plan, period: period, history: stored, snapshot: nil, now: sample.now, calendar: sample.utc)
        #expect(current.totalLine(w) == "19 GB of 30 GB used · 11 GB left · 13 days left")
        #expect(current.correctionLine(w) == "Includes 2 GB you added to match your carrier.")
        let earlier = try #require(plan.period(before: period, calendar: sample.utc))
        let past = PlanHistory(
            plan: plan, period: earlier, history: stored, snapshot: nil, now: sample.now, calendar: sample.utc)
        #expect(past.correctionLine(w) == nil)
    }

    @Test func aNegativeCorrectionSaysWhatItLeavesOut() {
        let current = PlanHistory(
            plan: corrected(-.gigabyte), period: period, history: stored, snapshot: nil, now: sample.now,
            calendar: sample.utc)
        #expect(current.totalFigure(w) == "16 GB")
        #expect(current.correctionLine(w) == "Leaves out 1 GB to match your carrier.")
    }

    @Test func aCorrectionCannotSubtractTodaysBytesAfterDisconnecting() {
        var snapshot = sample.snapshot
        snapshot.todayTotal = UsageTotals(bytesIn: .gigabyte, bytesOut: 0)
        snapshot.period?.countedBeforeToday = 0
        snapshot.period?.usedBeforeToday = 0
        let hour = HourUsage(start: sample.at("13:00"), totals: snapshot.todayTotal)
        let saved = UsageHistory(hours: [hour], apps: [], firstHour: hour.start)
        for live in [snapshot, nil] {
            let history = PlanHistory(
                plan: corrected(-600 * .megabyte), period: period, history: saved, snapshot: live,
                now: sample.now, calendar: sample.utc)
            #expect(history.used == .gigabyte)
            #expect(history.correctionLine(w) == nil)
        }
    }

    @Test func aPastPeriodShowsWhatWasCounted() throws {
        let earlier = try #require(older.period(before: period, calendar: sample.utc))
        let hour = HourUsage(
            start: day("2026-10-20 12:00", sample.utc), totals: UsageTotals(bytesIn: 18_200 * .megabyte, bytesOut: 0))
        let history = PlanHistory(
            plan: older, period: earlier, history: UsageHistory(hours: [hour], apps: [], firstHour: hour.start),
            snapshot: sample.snapshot, now: sample.now, calendar: sample.utc)
        #expect(history.title(w) == "15 Oct to 13 Nov")
        #expect(history.totalLine(w) == "18.2 GB of 30 GB used")
        #expect(history.days.count == 30)
        #expect(history.days.allSatisfy { !$0.isToday })
        #expect(history.paceLine(w) == "The dashed line marks 1 GB a day")
        #expect(!history.isCurrent)
    }

    @Test func aPeriodInAnotherYearNamesItsYears() {
        let plan = Plan(name: "Box", size: 30 * .gigabyte, periodDays: 30, startDay: calendarDay("2025-11-20"))
        let lastWinter = plan.period(containing: day("2025-12-20", sample.utc), calendar: sample.utc)
        let history = PlanHistory(
            plan: plan, period: lastWinter, history: stored, snapshot: nil, now: sample.now, calendar: sample.utc)
        #expect(history.title(w) == "20 Dec 2025 to 18 Jan 2026")
    }

    @Test func previousStopsAtTheFirstPeriodAndTheFirstSavedHour() {
        #expect(sample.plan.period(before: period, calendar: sample.utc) == nil)
        let history = PlanHistory(
            plan: older, period: period, history: stored, snapshot: sample.snapshot, now: sample.now,
            calendar: sample.utc)
        #expect(!history.canGoBack)
        let october = UsageHistory(hours: stored.hours, apps: [], firstHour: day("2026-10-20 12:00", sample.utc))
        let withOctober = PlanHistory(
            plan: older, period: period, history: october, snapshot: sample.snapshot, now: sample.now,
            calendar: sample.utc)
        #expect(withOctober.canGoBack)
    }

    @Test func nothingSavedAndNothingTodayIsEmpty() {
        let none = UsageHistory(hours: [], apps: [], firstHour: nil)
        let empty = PlanHistory(
            plan: sample.plan, period: period, history: none, snapshot: nil, now: sample.now, calendar: sample.utc)
        #expect(empty.isEmpty)
        let live = PlanHistory(
            plan: sample.plan, period: period, history: none, snapshot: sample.snapshot, now: sample.now,
            calendar: sample.utc)
        #expect(!live.isEmpty)
    }

    @Test func aDayWithAClockChangeHasItsOwnNumberOfHours() {
        let paris = calendar("Europe/Paris")
        let plan = Plan(name: "Box", size: 30 * .gigabyte, periodDays: 30, startDay: calendarDay("2026-03-14"))
        let none = UsageHistory(hours: [], apps: [], firstHour: nil)
        let spring = DayHistory(
            day: calendarDay("2026-03-29"), plan: plan, history: none, snapshot: nil,
            now: day("2026-04-02 12:00", paris), calendar: paris)
        let autumn = DayHistory(
            day: calendarDay("2026-10-25"), plan: plan, history: none, snapshot: nil,
            now: day("2026-10-28 12:00", paris), calendar: paris)
        #expect(spring.hours.count == 23)
        #expect(autumn.hours.count == 25)
        #expect(Set(autumn.hours.map(\.start)).count == 25)
    }

    @Test func aDayFoldsItsHoursInTheUsersTimeZone() {
        let paris = calendar("Europe/Paris")
        let plan = Plan(name: "Box", size: 30 * .gigabyte, periodDays: 30, startDay: calendarDay("2026-11-14"))
        let late = HourUsage(start: day("2026-11-28 23:00", paris), totals: UsageTotals(bytesIn: 300, bytesOut: 0))
        let early = HourUsage(start: day("2026-11-29 00:00", paris), totals: UsageTotals(bytesIn: 9, bytesOut: 0))
        let history = UsageHistory(hours: [late, early], apps: [], firstHour: late.start)
        let day28 = DayHistory(
            day: calendarDay("2026-11-28"), plan: plan, history: history, snapshot: nil,
            now: day("2026-12-01 12:00", paris), calendar: paris)
        #expect(day28.hours.count == 24)
        #expect(day28.hours.last == late)
        let period = PlanHistory(
            plan: plan, period: plan.period(containing: day("2026-12-01 12:00", paris), calendar: paris),
            history: history, snapshot: nil, now: day("2026-12-01 12:00", paris), calendar: paris)
        #expect(period.days.first { $0.day == calendarDay("2026-11-28") }?.bytes == 300)
        #expect(period.days.first { $0.day == calendarDay("2026-11-29") }?.bytes == 9)
    }

    @Test func theRankingShowsFiveAppsThenMacOSThenTheRest() {
        let named = (1...17).map { usage(.named("app\($0)"), $0 == 1 ? 10_000 : 20 - Bytes($0)) }
        let apps = named + [usage(sample.dns, 30), usage(.other, 10), usage(.named("idle"), 0)]
        let history = PlanHistory(
            plan: sample.plan, period: period, history: UsageHistory(hours: [], apps: apps, firstHour: nil),
            snapshot: nil, now: sample.now, calendar: sample.utc)
        let ranking = history.ranking
        #expect(ranking.map(\.item) == (1...5).map { .app(.named("app\($0)")) } + [.macOS, .more(12)])
        #expect(ranking[5].bytes == 40 * .megabyte)
        #expect(ranking[6].bytes == 102 * .megabyte)
        #expect(ranking[0].fraction == 1)
        #expect(ranking[5].fraction == 0.004)
        #expect(ranking.map { $0.title(name: \.shortName) }.suffix(2) == ["macOS", "12 more apps"])
        #expect(RankLine(item: .more(1), bytes: 1, fraction: 1).title(name: \.shortName) == "1 more app")
    }

    @Test func theLargestRowFillsItsBar() {
        let apps = [usage(sample.safari, 100)] + (1...10).map { usage(.named("app\($0)"), 30) }
        let history = PlanHistory(
            plan: sample.plan, period: period, history: UsageHistory(hours: [], apps: apps, firstHour: nil),
            snapshot: nil, now: sample.now, calendar: sample.utc)
        #expect(history.ranking.last == RankLine(item: .more(6), bytes: 180 * .megabyte, fraction: 1))
        #expect(history.ranking.first?.fraction == 100.0 / 180.0)
    }

    @Test func everyDayOfThePeriodIsListedEvenWithoutData() {
        let hour = HourUsage(
            start: day("2026-11-20 08:00", sample.utc), totals: UsageTotals(bytesIn: 500 * .megabyte, bytesOut: 0))
        var elsewhere = sample.snapshot
        elsewhere.planID = UUID()
        let history = PlanHistory(
            plan: sample.plan, period: period, history: UsageHistory(hours: [hour], apps: [], firstHour: hour.start),
            snapshot: elsewhere, now: sample.now, calendar: sample.utc)
        #expect(history.days.count == 18)
        #expect(history.days.filter { $0.bytes > 0 }.map(\.day) == [calendarDay("2026-11-20")])
        #expect(history.days.last == DayUsage(day: calendarDay("2026-12-01"), bytes: 0, isToday: true))
        #expect(history.totalFigure(w) == "500 MB")
    }

    @Test func todaysDayUsesTheLiveFigures() {
        let stale = UsageHistory(hours: [], apps: [usage(sample.slack, 999)], firstHour: nil)
        let today = DayHistory(
            day: calendarDay("2026-12-01"), plan: sample.plan, history: stale, snapshot: sample.snapshot,
            now: sample.now, calendar: sample.utc)
        #expect(
            today.ranking.map(\.item) == [
                .app(sample.safari), .app(sample.xcode), .app(sample.mail), .app(sample.node), .macOS,
            ])
        #expect(today.ranking.last?.bytes == 30 * .megabyte)
        #expect(today.title(w) == "1 Dec")
        #expect(today.rankingTitle(w) == "Top apps on 1 Dec")
        #expect(today.hours.count == 24)
        let before = DayHistory(
            day: calendarDay("2026-11-28"), plan: sample.plan, history: stale, snapshot: sample.snapshot,
            now: sample.now, calendar: sample.utc)
        #expect(before.ranking.map(\.item) == [.app(sample.slack)])
    }

    @Test func aDaysSummaryNamesItsRange() {
        let hour = HourUsage(
            start: day("2026-11-28 14:00", sample.utc), totals: UsageTotals(bytesIn: 300 * .megabyte, bytesOut: 0))
        let history = DayHistory(
            day: calendarDay("2026-11-28"), plan: sample.plan,
            history: UsageHistory(hours: [hour], apps: [], firstHour: hour.start), snapshot: nil, now: sample.now,
            calendar: sample.utc)
        #expect(
            history.accessibilitySummary(w)
                == "Data used per hour on 28 November. Between 0 megabytes and 300 megabytes an hour.")
    }

    @Test func rangesAreWrittenWithTo() {
        #expect(w.range(from: calendarDay("2026-11-14"), through: calendarDay("2026-12-13")) == "14 Nov to 13 Dec")
        #expect(w.dayInFull(calendarDay("2026-11-14")) == "14 November")
    }
}
