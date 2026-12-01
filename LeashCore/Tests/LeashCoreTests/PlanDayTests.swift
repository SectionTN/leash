import Foundation
import Testing

@testable import LeashCore

struct PlanDayTests {
    let cal = calendar("Europe/Paris")
    let safari = AppKey.signed(team: "apple", identifier: "com.apple.Safari")
    let dec1 = calendarDay("2026-12-01")

    func hotspot(correction: UsageCorrection? = nil) -> Plan {
        Plan(
            id: UUID(uuidString: "6F9619FF-8B86-D011-B42D-00C04FC964FF")!, name: "iPhone hotspot", size: 30 * .gigabyte,
            periodDays: 30, startDay: calendarDay("2026-11-14"), correction: correction)
    }

    func planDay(counted: Bytes = 0, correction: UsageCorrection? = nil) -> PlanDay {
        PlanDay(plan: hotspot(correction: correction), day: dec1, countedBeforeToday: counted, todayPerApp: [:])
    }

    @Test func aCorrectionForThisPeriodSetsTheAllowance() {
        let sample = planDay(correction: UsageCorrection(periodStart: calendarDay("2026-11-14"), bytes: 17 * .gigabyte))
        #expect(sample.usedBeforeToday(calendar: cal) == 17 * .gigabyte)
        #expect(sample.todayLimit(topUps: [], calendar: cal) == 1 * .gigabyte)
    }

    @Test func aTopUpRaisesTodaysLimit() {
        let sample = planDay(correction: UsageCorrection(periodStart: calendarDay("2026-11-14"), bytes: 17 * .gigabyte))
        let topUp = TopUp(planID: sample.plan.id, day: dec1, app: nil, bytes: .defaultTopUp)
        #expect(sample.todayLimit(topUps: [topUp], calendar: cal) == 1_200 * .megabyte)
    }

    @Test func aCorrectionForAnotherPeriodIsIgnored() {
        let sample = planDay(
            counted: 5 * .gigabyte,
            correction: UsageCorrection(periodStart: calendarDay("2026-10-15"), bytes: 17 * .gigabyte))
        #expect(sample.usedBeforeToday(calendar: cal) == 5 * .gigabyte)
    }

    @Test func aNegativeCorrectionNeverGoesBelowZero() {
        let sample = planDay(
            counted: 1 * .gigabyte,
            correction: UsageCorrection(periodStart: calendarDay("2026-11-14"), bytes: -3 * .gigabyte))
        #expect(sample.usedBeforeToday(calendar: cal) == 0)
    }

    @Test func addedBytesCountForToday() {
        var sample = planDay()
        let at = day("2026-12-01 10:00", cal)
        sample.add([safari: UsageTotals(bytesIn: 100, bytesOut: 10)], at: at, calendar: cal)
        sample.add([safari: UsageTotals(bytesIn: 100, bytesOut: 10)], at: at, calendar: cal)
        #expect(sample.today.total == UsageTotals(bytesIn: 200, bytesOut: 20))
    }

    @Test func holdsOnlyItsOwnDay() {
        let sample = planDay()
        #expect(sample.holds(day("2026-12-01 23:59", cal), calendar: cal))
        #expect(!sample.holds(day("2026-12-02 00:00", cal), calendar: cal))
    }

    @Test func thePeriodSnapshotMatchesTheSampleDay() {
        let sample = planDay(correction: UsageCorrection(periodStart: calendarDay("2026-11-14"), bytes: 17 * .gigabyte))
        #expect(
            sample.periodSnapshot(calendar: cal)
                == PeriodSnapshot(
                    start: calendarDay("2026-11-14"), end: calendarDay("2026-12-14"), daysLeft: 13,
                    countedBeforeToday: 0,
                    usedBeforeToday: 17 * .gigabyte))
    }

    @Test func reachingTheCarriersNumberSetsTheCorrection() {
        let period = PeriodSnapshot(
            start: calendarDay("2026-11-14"), end: calendarDay("2026-12-14"), daysLeft: 13,
            countedBeforeToday: 17 * .gigabyte, usedBeforeToday: 17 * .gigabyte)
        let correction = UsageCorrection.reaching(18 * .gigabyte, period: period, todayTotal: 600 * .megabyte)
        #expect(correction == UsageCorrection(periodStart: calendarDay("2026-11-14"), bytes: 400 * .megabyte))
        let corrected = PlanDay(
            plan: hotspot(correction: correction), day: dec1, countedBeforeToday: 17 * .gigabyte,
            todayPerApp: [safari: UsageTotals(bytesIn: 600 * .megabyte, bytesOut: 0)])
        #expect(corrected.usedBeforeToday(calendar: cal) + corrected.today.total.total == 18 * .gigabyte)
    }

    @Test func movingToTheNextDayCarriesTodayIntoThePeriod() {
        let sample = PlanDay(
            plan: hotspot(), day: dec1, countedBeforeToday: 2 * .gigabyte,
            todayPerApp: [safari: UsageTotals(bytesIn: 600 * .megabyte, bytesOut: 0)])
        let next = sample.moved(to: day("2026-12-02 00:00", cal), calendar: cal)
        #expect(next.countedBeforeToday == 2_600 * .megabyte)
        #expect(next.today == TodayUsage(day: calendarDay("2026-12-02")))
    }

    @Test func movingIntoANewPeriodStartsFromZero() {
        let sample = PlanDay(
            plan: hotspot(), day: calendarDay("2026-12-13"), countedBeforeToday: 29 * .gigabyte,
            todayPerApp: [safari: UsageTotals(bytesIn: 600 * .megabyte, bytesOut: 0)])
        let next = sample.moved(to: day("2026-12-14 00:00", cal), calendar: cal)
        #expect(next.countedBeforeToday == 0)
        #expect(next.today.total == .zero)
    }

    @Test func anEstimateKeepsCountingNewBytes() {
        let current = PlanDay(
            plan: hotspot(), day: dec1, countedBeforeToday: 2 * .gigabyte,
            todayPerApp: [safari: UsageTotals(bytesIn: 100 * .megabyte, bytesOut: 0)])
        let estimate = PlanDay.estimate(
            for: hotspot(), from: current, at: day("2026-12-01 10:00", cal),
            adding: [safari: UsageTotals(bytesIn: 5 * .megabyte, bytesOut: 0)], calendar: cal)
        #expect(estimate.countedBeforeToday == 2 * .gigabyte)
        #expect(estimate.today.total.total == 105 * .megabyte)
    }

    @Test func anEstimateForAnotherPlanStartsFromTheNewBytes() {
        let other = Plan(name: "Router", size: 100 * .gigabyte, periodDays: 30, startDay: calendarDay("2026-11-03"))
        let current = PlanDay(
            plan: hotspot(), day: dec1, countedBeforeToday: 2 * .gigabyte,
            todayPerApp: [safari: UsageTotals(bytesIn: 100 * .megabyte, bytesOut: 0)])
        let estimate = PlanDay.estimate(
            for: other, from: current, at: day("2026-12-01 10:00", cal),
            adding: [safari: UsageTotals(bytesIn: 5 * .megabyte, bytesOut: 0)], calendar: cal)
        #expect(estimate.plan == other)
        #expect(estimate.countedBeforeToday == 0)
        #expect(estimate.today.total.total == 5 * .megabyte)
    }

    @Test func anEstimateOnTheNextDayMovesTodayIntoThePeriod() {
        let current = PlanDay(
            plan: hotspot(), day: dec1, countedBeforeToday: 2 * .gigabyte,
            todayPerApp: [safari: UsageTotals(bytesIn: 100 * .megabyte, bytesOut: 0)])
        let estimate = PlanDay.estimate(
            for: hotspot(), from: current, at: day("2026-12-02 00:00", cal),
            adding: [safari: UsageTotals(bytesIn: 5 * .megabyte, bytesOut: 0)], calendar: cal)
        #expect(estimate.countedBeforeToday == 2_100 * .megabyte)
        #expect(estimate.today.total.total == 5 * .megabyte)
    }
}
