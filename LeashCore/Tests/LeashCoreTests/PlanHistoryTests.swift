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

    func headline(_ history: PlanHistory) -> [String] {
        let headline = HistoryHeadline(history: history, pointed: nil, wording: w)
        return [headline.figure] + headline.lines
    }

    @Test func theSamplePeriodReadsLikeTheDesign() {
        let history = PlanHistory(
            plan: sample.plan, period: period, history: stored, snapshot: sample.snapshot, now: sample.now,
            calendar: sample.utc)
        #expect(history.title(w) == "14 Nov to 13 Dec")
        #expect(headline(history) == ["17.6 GB", "of 30 GB used", "12.4 GB left for 13 days"])
        #expect(history.days.count == 18)
        #expect(history.daysToCome == 12)
        #expect(history.restingDay == 17)
        #expect(history.times(calendar: sample.utc, wording: w) == nil)
        #expect(history.days.last == DayUsage(day: calendarDay("2026-12-01"), bytes: 600 * .megabyte, isToday: true))
        #expect(history.evenPace == .gigabyte)
        #expect(history.paceLabel(w) == "1 GB a day")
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
        let times = history.times(calendar: sample.utc, wording: w)
        #expect(times?.hours == 24)
        #expect(times?.labels.map(\.index) == [0, 6, 12, 18])
    }

    @Test func aCorrectionCountsOnlyInItsOwnPeriod() throws {
        let plan = corrected(2 * .gigabyte)
        let current = PlanHistory(
            plan: plan, period: period, history: stored, snapshot: nil, now: sample.now, calendar: sample.utc)
        #expect(headline(current) == ["19 GB", "of 30 GB used", "11 GB left for 13 days"])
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
        #expect(current.used == 16 * .gigabyte)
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
        #expect(headline(history) == ["18.2 GB", "of 30 GB used", "15 Oct to 13 Nov"])
        #expect(history.days.count == 30)
        #expect(history.days.allSatisfy { !$0.isToday })
        #expect(history.days[history.restingDay].day == calendarDay("2026-10-20"))
        #expect(history.paceLine(w) == "The dashed line marks 1 GB a day")
        #expect(!history.isCurrent)
    }

    /// The sheet that adds the plan says 1.6 GB a day.
    @Test func theDashedLineRoundsDownLikeThePlansDailyAmount() {
        let plan = Plan(name: "Phone", size: 50 * .gigabyte, periodDays: 30, startDay: calendarDay("2026-11-14"))
        let history = PlanHistory(
            plan: plan, period: plan.period(containing: sample.now, calendar: sample.utc), history: stored,
            snapshot: nil, now: sample.now, calendar: sample.utc)
        #expect(history.paceLabel(w) == "1.6 GB a day")
        #expect(history.paceLine(w).hasPrefix("The dashed line marks 1.6 GB a day"))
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

    @Test func theRankingShowsSixRowsWithMacOSInItsPlace() {
        let named = (1...17).map { usage(.named("app\($0)"), $0 == 1 ? 10_000 : 20 - Bytes($0)) }
        let apps = named + [usage(sample.dns, 30), usage(.other, 10), usage(.named("idle"), 0)]
        let history = PlanHistory(
            plan: sample.plan, period: period, history: UsageHistory(hours: [], apps: apps, firstHour: nil),
            snapshot: nil, now: sample.now, calendar: sample.utc)
        let rows = history.ranking.rows
        #expect(
            rows.map(\.item) == [.app(.named("app1")), .macOS] + (2...5).map { .app(.named("app\($0)")) })
        #expect(rows[1].bytes == 40 * .megabyte)
        #expect(rows[0].fraction == 1)
        #expect(rows[1].fraction == 0.004)
        #expect(rows.map { $0.title(name: \.shortName) }.prefix(2) == ["app1", "macOS"])
        #expect(history.ranking.restLine(w) == "12 more apps used 102 MB")
    }

    @Test func aRankingWithoutMacOSShowsSixApps() {
        func ranking(_ count: Int) -> Ranking {
            let apps = (1...count).map { usage(.named("app\($0)"), 20 - Bytes($0)) }
            return PlanHistory(
                plan: sample.plan, period: period, history: UsageHistory(hours: [], apps: apps, firstHour: nil),
                snapshot: nil, now: sample.now, calendar: sample.utc
            ).ranking
        }
        #expect(ranking(6).rows.count == 6)
        #expect(ranking(6).restLine(w) == nil)
        #expect(ranking(7).rows.count == 6)
        #expect(ranking(7).restLine(w) == "1 more app used 13 MB")
    }

    @Test func theLargestRowFillsItsBarWhateverTheRestUsed() {
        let apps = [usage(sample.safari, 100)] + (1...10).map { usage(.named("app\($0)"), 30) }
        let history = PlanHistory(
            plan: sample.plan, period: period, history: UsageHistory(hours: [], apps: apps, firstHour: nil),
            snapshot: nil, now: sample.now, calendar: sample.utc)
        #expect(history.ranking.rows.first?.fraction == 1)
        #expect(history.ranking.rows.last?.fraction == 0.3)
        #expect(history.ranking.restLine(w) == "5 more apps used 150 MB")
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
        #expect(history.used == 500 * .megabyte)
    }

    @Test func todaysDayUsesTheLiveFigures() {
        let stale = UsageHistory(hours: [], apps: [usage(sample.slack, 999)], firstHour: nil)
        let today = DayHistory(
            day: calendarDay("2026-12-01"), plan: sample.plan, history: stale, snapshot: sample.snapshot,
            now: sample.now, calendar: sample.utc)
        #expect(
            today.ranking.rows.map(\.item) == [
                .app(sample.safari), .app(sample.xcode), .app(sample.mail), .macOS, .app(sample.node),
            ])
        #expect(today.ranking.rows[3].bytes == 30 * .megabyte)
        #expect(today.used == 600 * .megabyte)
        #expect(today.title(w) == "1 Dec")
        #expect(today.rankingTitle(w) == "Top apps on 1 Dec")
        #expect(today.hours.count == 24)
        let before = DayHistory(
            day: calendarDay("2026-11-28"), plan: sample.plan, history: stale, snapshot: sample.snapshot,
            now: sample.now, calendar: sample.utc)
        #expect(before.ranking.rows.map(\.item) == [.app(sample.slack)])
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

    @Test func theChartNamesEveryWeekTodayAndTheLastDay() {
        let history = PlanHistory(
            plan: sample.plan, period: period, history: stored, snapshot: nil, now: sample.now, calendar: sample.utc)
        #expect(
            history.labels(slot: 24.6, wording: w) == [
                ChartLabel(index: 17, text: "Today", isToday: true), ChartLabel(index: 0, text: "14 Nov"),
                ChartLabel(index: 29, text: "13 Dec"), ChartLabel(index: 7, text: "21 Nov"),
                ChartLabel(index: 14, text: "28 Nov"),
            ])
        #expect(history.labels(slot: 70, wording: w).count == 19)
    }

    @Test func aLongPeriodNamesFewerDaysAndAOneDayPeriodOnlyToday() {
        func labels(_ days: Int, _ start: String, slot: Double) -> [ChartLabel] {
            let plan = Plan(name: "Box", size: .gigabyte, periodDays: days, startDay: calendarDay(start))
            let history = PlanHistory(
                plan: plan, period: plan.period(containing: sample.now, calendar: sample.utc), history: stored,
                snapshot: nil, now: sample.now, calendar: sample.utc)
            return history.labels(slot: slot, wording: w)
        }
        #expect(labels(365, "2026-01-01", slot: 2).map(\.index) == [334, 0, 364, 56, 112, 168, 224, 280])
        #expect(labels(1, "2026-11-14", slot: 738) == [ChartLabel(index: 0, text: "Today", isToday: true)])
    }

    @Test func anOpenDayNamesEverySixthHourAcrossAClockChange() {
        let paris = calendar("Europe/Paris")
        let wording = Wording(locale: w.locale, timeZone: paris.timeZone)
        let none = UsageHistory(hours: [], apps: [], firstHour: nil)
        func labels(_ date: String) -> [ChartLabel] {
            DayHistory(
                day: calendarDay(date), plan: sample.plan, history: none, snapshot: nil,
                now: day("2026-12-01 12:00", paris), calendar: paris
            ).labels(calendar: paris, wording: wording)
        }
        #expect(labels("2026-11-28").last?.text == "18:00")
        #expect(labels("2026-11-28").map(\.index) == [0, 6, 12, 18])
        #expect(labels("2026-03-29").map(\.index) == [0, 5, 11, 17])
        #expect(labels("2026-10-25").map(\.index) == [0, 7, 13, 19])
    }

    @Test func theBusiestHourIsTheFirstOfTheLargest() {
        func busiest(_ used: [String: Bytes]) -> Int? {
            let hours = used.map {
                HourUsage(
                    start: day("2026-11-28 \($0.key)", sample.utc), totals: UsageTotals(bytesIn: $0.value, bytesOut: 0))
            }
            return DayHistory(
                day: calendarDay("2026-11-28"), plan: sample.plan,
                history: UsageHistory(hours: hours, apps: [], firstHour: nil), snapshot: nil, now: sample.now,
                calendar: sample.utc
            ).busiest
        }
        #expect(busiest(["09:00": 40, "14:00": 90, "20:00": 90]) == 14)
        #expect(busiest([:]) == nil)
    }

    @Test func rangesAreWrittenWithTo() {
        #expect(w.range(from: calendarDay("2026-11-14"), through: calendarDay("2026-12-13")) == "14 Nov to 13 Dec")
        #expect(w.dayInFull(calendarDay("2026-11-14")) == "14 November")
    }
}
