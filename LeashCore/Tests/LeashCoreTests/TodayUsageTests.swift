import Foundation
import Testing

@testable import LeashCore

struct TodayUsageTests {
    let cal = calendar("Africa/Tunis")
    let claude = AppKey.identifier("com.anthropic.claude-code")
    let plan = UUID()
    let otherPlan = UUID()

    @Test func addsWithinOneDay() {
        var today = TodayUsage(day: CalendarDay(year: 2026, month: 11, day: 30))
        today.add([claude: UsageTotals(bytesIn: 100, bytesOut: 10)], at: day("2026-11-30 09:00", cal), calendar: cal)
        today.add(
            [claude: UsageTotals(bytesIn: 50, bytesOut: 5), .other: UsageTotals(bytesIn: 7, bytesOut: 0)],
            at: day("2026-11-30 23:59", cal), calendar: cal)
        #expect(today.perApp[claude] == UsageTotals(bytesIn: 150, bytesOut: 15))
        #expect(today.total == UsageTotals(bytesIn: 157, bytesOut: 15))
    }

    @Test func aNewDayStartsFromZero() {
        var today = TodayUsage(day: CalendarDay(year: 2026, month: 11, day: 30))
        today.add([claude: UsageTotals(bytesIn: 100, bytesOut: 0)], at: day("2026-11-30 23:59", cal), calendar: cal)
        today.add([claude: UsageTotals(bytesIn: 40, bytesOut: 0)], at: day("2026-12-01 00:01", cal), calendar: cal)
        #expect(today.day == CalendarDay(year: 2026, month: 12, day: 1))
        #expect(today.perApp[claude] == UsageTotals(bytesIn: 40, bytesOut: 0))
    }

    @Test func dayTopUpsRaiseTheLimitOnlyForThatPlanAndDay() {
        let topUps = [
            TopUp(planID: plan, day: CalendarDay(year: 2026, month: 11, day: 30), app: nil, bytes: .defaultTopUp),
            TopUp(planID: plan, day: CalendarDay(year: 2026, month: 11, day: 29), app: nil, bytes: .gigabyte),
            TopUp(planID: otherPlan, day: CalendarDay(year: 2026, month: 11, day: 30), app: nil, bytes: .gigabyte),
            TopUp(planID: plan, day: CalendarDay(year: 2026, month: 11, day: 30), app: claude, bytes: .gigabyte),
        ]
        #expect(dayTopUp(topUps, planID: plan, day: CalendarDay(year: 2026, month: 11, day: 30)) == .defaultTopUp)
    }

    @Test func appTopUpsAreGroupedPerApp() {
        let today = CalendarDay(year: 2026, month: 11, day: 30)
        let topUps = [
            TopUp(planID: plan, day: today, app: claude, bytes: .defaultTopUp),
            TopUp(planID: plan, day: today, app: claude, bytes: .defaultTopUp),
            TopUp(planID: plan, day: today, app: nil, bytes: .gigabyte),
            TopUp(planID: otherPlan, day: today, app: claude, bytes: .gigabyte),
        ]
        #expect(appTopUps(topUps, planID: plan, day: today) == [claude: 2 * .defaultTopUp])
    }
}
