import Foundation
import Testing

@testable import LeashCore

struct HistoryPositionTests {
    let sample = SampleDay()
    let plan = Plan(name: "Mobile", size: .gigabyte, periodDays: 3, startDay: calendarDay("2026-11-27"))

    @Test func returningToTheCurrentPeriodFollowsTheNextRenewal() {
        var position = HistoryPosition()
        let calendar = sample.utc
        let now = sample.now
        let renewed = day("2026-12-03", calendar)
        position.previous(plan: plan, now: now, calendar: calendar)
        position.previous(plan: plan, now: now, calendar: calendar)
        #expect(position.request(plan: plan, now: renewed, calendar: calendar).from == day("2026-11-27", calendar))
        position.next(plan: plan, now: now, calendar: calendar)
        #expect(position.request(plan: plan, now: now, calendar: calendar).from == day("2026-11-30", calendar))
        #expect(position.request(plan: plan, now: renewed, calendar: calendar).from == renewed)
    }

    @Test func selectionStopsAtBothEndsAndNeverOpensAFutureDay() {
        var position = HistoryPosition()
        let dates = ["2026-11-30", "2026-12-01"].map { calendarDay($0) }
        let bars = dates.map { DayUsage(day: $0, bytes: 0, isToday: $0 == dates.last) }
        position.move(.earlier, in: bars)
        #expect(position.highlighted == dates.last)
        position.move(.earlier, in: bars)
        position.move(.earlier, in: bars)
        #expect(position.highlighted == dates.first)
        position.move(.later, in: bars)
        position.move(.later, in: bars)
        #expect(position.highlighted == dates.last)
        position.open(calendarDay("2026-12-02"), in: bars, byPointer: false)
        #expect(position.openDay == nil)
        position.open(dates[0], in: bars, byPointer: false)
        #expect(position.openDay == dates.first)
        position.close()
        #expect(position.openDay == nil)
        #expect(position.highlighted == dates.first)
        position.previous(plan: plan, now: sample.now, calendar: sample.utc)
        #expect(position.highlighted == nil)
    }

    @Test func pointingNeverOpensADayAndLeavingReturnsToThePeriod() {
        var position = HistoryPosition()
        let bars = ["2026-11-30", "2026-12-01"].map { DayUsage(day: calendarDay($0), bytes: 0, isToday: false) }
        position.point(at: bars[0].day, in: bars)
        #expect(position.highlighted == bars[0].day)
        #expect(position.openDay == nil)
        position.point(at: calendarDay("2026-12-02"), in: bars)
        #expect(position.highlighted == nil)
        position.point(at: bars[1].day, in: bars)
        position.pointerLeft()
        #expect(position.highlighted == nil)
    }

    @Test func aDaySelectedWithTheKeyboardStaysUntilThePointerMovesOverTheChart() {
        var position = HistoryPosition()
        let bars = ["2026-11-30", "2026-12-01"].map { DayUsage(day: calendarDay($0), bytes: 0, isToday: false) }
        position.move(.earlier, in: bars)
        position.pointerLeft()
        #expect(position.highlighted == bars[1].day)
        position.open(bars[1].day, in: bars, byPointer: false)
        // The chart goes away under a resting pointer, which reads as a pointer that left.
        position.pointerLeft()
        position.close()
        #expect(position.highlighted == bars[1].day)
        position.point(at: bars[0].day, in: bars)
        #expect(position.highlighted == bars[0].day)
        position.move(.later, in: bars)
        #expect(position.highlighted == bars[1].day)
        position.open(bars[1].day, in: bars, byPointer: false)
        position.close()
        #expect(position.highlighted == bars[1].day)
    }

    /// The hours open a day without pointing at it first, and so does a click after the keyboard chose another day.
    @Test(arguments: [false, true])
    func aDayOpenedWithThePointerReturnsToThePeriod(afterTheKeyboard: Bool) {
        var position = HistoryPosition()
        let bars = ["2026-11-30", "2026-12-01"].map { DayUsage(day: calendarDay($0), bytes: 0, isToday: false) }
        if afterTheKeyboard { position.move(.earlier, in: bars) }
        position.open(bars[0].day, in: bars, byPointer: true)
        #expect(position.openDay == bars[0].day)
        position.close()
        #expect(position.openDay == nil)
        #expect(position.highlighted == nil)
    }

    @Test func aDayPointedAtAndOpenedWithTheKeyboardStaysSelected() {
        var position = HistoryPosition()
        let bars = ["2026-11-30", "2026-12-01"].map { DayUsage(day: calendarDay($0), bytes: 0, isToday: false) }
        position.point(at: bars[0].day, in: bars)
        position.open(bars[0].day, in: bars, byPointer: false)
        position.close()
        #expect(position.highlighted == bars[0].day)
    }

    @Test func anOpenDayUsesItsOwnRangeAcrossAClockChangeAndRenewal() throws {
        var calendar = sample.utc
        calendar.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        let sunday = calendarDay("2026-11-01")
        let plan = Plan(name: "Mobile", size: .gigabyte, periodDays: 2, startDay: calendarDay("2026-10-31"))
        var position = HistoryPosition()
        position.open(sunday, in: [DayUsage(day: sunday, bytes: 0, isToday: true)], byPointer: true)
        let monday = day("2026-11-02", calendar)
        let request = position.request(plan: plan, now: monday, calendar: calendar)
        #expect(request.planID == plan.id)
        #expect(request.from == day("2026-11-01", calendar))
        #expect(request.to == monday)
        #expect(request.to.timeIntervalSince(request.from) == 25 * 3600)
        position.close()
        #expect(position.request(plan: plan, now: monday, calendar: calendar).from == monday)
    }

    @MainActor
    @Test func aLateResultCannotReplaceTheNewSelectionAndRetryKeepsTheLastReading() async {
        let loader = HistoryLoader()
        let first = HistoryRequest(planID: plan.id, from: day("2026-11-30", sample.utc), to: sample.now)
        let second = HistoryRequest(planID: sample.planID, from: first.from, to: first.to)
        let saved = UsageHistory(hours: [], apps: [], firstHour: first.from)
        func query(_ request: HistoryRequest) -> HistoryQuery {
            loader.query(request, reachable: true, snapshot: sample.snapshot, now: sample.now, retry: 0)
        }
        await loader.load(query(first)) {
            await loader.load(query(second)) { .success(saved) }
            return .failure(.unreachable)
        }
        #expect(loader.state(for: first) == .loading)
        #expect(loader.state(for: second) == .loaded(saved))
        await loader.load(query(second)) { .failure(.unreachable) }
        #expect(loader.state(for: second) == .loaded(saved))
        await loader.load(query(first)) { .failure(.refused("No store")) }
        #expect(loader.state(for: first) == .failed(.refused("No store")))
        #expect(loader.state(for: second) == .loaded(saved))
    }
}
