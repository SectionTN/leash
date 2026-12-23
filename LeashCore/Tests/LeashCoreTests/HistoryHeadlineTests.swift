import Foundation
import Testing

@testable import LeashCore

struct HistoryHeadlineTests {
    let sample = SampleDay()
    let w = Wording(locale: Locale(identifier: "en_GB"), timeZone: TimeZone(identifier: "UTC")!)

    /// 1 GB at noon from 14 to 30 November, but 1.4 GB on the 26th and 600 MB on the 27th: 17 GB.
    var stored: UsageHistory {
        let hours = (14...30).map { date -> HourUsage in
            let bytes: Bytes = date == 26 ? 1_400 * .megabyte : date == 27 ? 600 * .megabyte : .gigabyte
            return HourUsage(
                start: day("2026-11-\(date) 12:00", sample.utc), totals: UsageTotals(bytesIn: bytes, bytesOut: 0))
        }
        return UsageHistory(hours: hours, apps: [], firstHour: hours.first?.start)
    }

    var current: PlanHistory {
        PlanHistory(
            plan: sample.plan, period: sample.plan.period(containing: sample.now, calendar: sample.utc),
            history: stored, snapshot: sample.snapshot, now: sample.now, calendar: sample.utc)
    }

    @Test func noDayPointedAtShowsThePeriod() {
        let headline = HistoryHeadline(history: current, pointed: nil, wording: w)
        #expect(headline.figure == "17.6 GB")
        #expect(headline.lines == ["of 30 GB used", "12.4 GB left for 13 days"])
        #expect(headline.spoken == "17.6 gigabytes of 30 gigabytes used. 12.4 gigabytes left for 13 days.")
    }

    @Test(arguments: [("en_GB", "Thu", "26 Nov"), ("en_US", "Thu", "Nov 26"), ("fr_FR", "jeu.", "26 nov.")])
    func aPointedDayIsWrittenInTheUsersLocale(locale: String, weekday: String, date: String) throws {
        let wording = Wording(locale: Locale(identifier: locale), timeZone: w.timeZone)
        let headline = HistoryHeadline(history: current, pointed: calendarDay("2026-11-26"), wording: wording)
        #expect(headline.bytes == 1_400 * .megabyte)
        let line = try #require(headline.lines.first)
        #expect(headline.lines.count == 1)
        #expect(line.hasPrefix("used on \(weekday)") && line.hasSuffix(date))
    }

    @Test func aPointedDayIsSpokenInFull() {
        let headline = HistoryHeadline(history: current, pointed: calendarDay("2026-11-26"), wording: w)
        #expect(headline.figure == "1.4 GB")
        #expect(headline.spoken == "1.4 gigabytes used on Thursday 26 November.")
    }

    @Test func todayIsCalledToday() {
        let headline = HistoryHeadline(history: current, pointed: calendarDay("2026-12-01"), wording: w)
        #expect(headline.figure == "600 MB")
        #expect(headline.lines == ["used today"])
        #expect(headline.spoken == "600 megabytes used today.")
    }

    @Test func aDayOutsideThePeriodShowsThePeriod() {
        let headline = HistoryHeadline(history: current, pointed: calendarDay("2026-12-02"), wording: w)
        #expect(headline == HistoryHeadline(history: current, pointed: nil, wording: w))
    }

    @Test func aPastPeriodSaysItsDatesAndNoDaysLeft() throws {
        let plan = Plan(name: "Box", size: 30 * .gigabyte, periodDays: 30, startDay: calendarDay("2025-10-15"))
        func headline(on now: Date, pointed: CalendarDay? = nil) -> HistoryHeadline {
            let shown = plan.period(containing: day("2025-12-20", sample.utc), calendar: sample.utc)
            let hour = HourUsage(
                start: day("2025-12-18 12:00", sample.utc),
                totals: UsageTotals(bytesIn: 18_200 * .megabyte, bytesOut: 0))
            let history = PlanHistory(
                plan: plan, period: shown, history: UsageHistory(hours: [hour], apps: [], firstHour: hour.start),
                snapshot: nil, now: now, calendar: sample.utc)
            return HistoryHeadline(history: history, pointed: pointed, wording: w)
        }
        let past = headline(on: sample.now)
        #expect(past.figure == "18.2 GB")
        #expect(past.lines == ["of 30 GB used", "14 Dec 2025 to 12 Jan 2026"])
        #expect(
            headline(on: sample.now, pointed: calendarDay("2025-12-18")).lines.first?.hasSuffix("18 Dec 2025") == true)
    }

    @Test func anOpenDaySaysItsDate() {
        func headline(_ date: String) -> HistoryHeadline {
            let history = DayHistory(
                day: calendarDay(date), plan: sample.plan, history: stored, snapshot: sample.snapshot, now: sample.now,
                calendar: sample.utc)
            return HistoryHeadline(day: history, wording: w)
        }
        #expect(headline("2026-11-26").figure == "1.4 GB")
        #expect(headline("2026-11-26").lines == ["used on", "26 November"])
        #expect(headline("2026-11-26").spoken == "1.4 gigabytes used on 26 November.")
        #expect(headline("2026-12-01").figure == "600 MB")
        #expect(headline("2026-12-01").lines == ["used today"])
    }

    @Test func anHourSaysItsDayAndTime() {
        let hour = HourUsage(
            start: day("2026-12-08 14:00", sample.utc), totals: UsageTotals(bytesIn: 186 * .megabyte, bytesOut: 0))
        let headline = HistoryHeadline(hour: hour, wording: w)
        #expect(headline.figure == "186 MB")
        #expect(headline.lines == ["on 8 December", "at 14:00"])
        #expect(headline.spoken == "186 megabytes on 8 December at 14:00.")
    }

    @Test func anHourThatRepeatsSaysItsOffset() {
        let paris = Wording(locale: w.locale, timeZone: TimeZone(identifier: "Europe/Paris")!)
        func line(_ utc: String) -> String? {
            HistoryHeadline(hour: HourUsage(start: day(utc, sample.utc), totals: .zero), wording: paris).lines.last
        }
        #expect(line("2026-10-25 00:00")?.hasSuffix("2:00 UTC+02:00") == true)
        #expect(line("2026-10-25 01:00")?.hasSuffix("2:00 UTC+01:00") == true)
        #expect(line("2026-10-25 12:00") == "at 13:00")
    }
}
