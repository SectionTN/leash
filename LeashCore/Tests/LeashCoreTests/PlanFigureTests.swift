import Foundation
import Testing

@testable import LeashCore

struct PlanFigureTests {
    let sample = SampleDay()
    let w = Wording(locale: Locale(identifier: "en_GB"), timeZone: TimeZone(identifier: "UTC")!)

    private func usedUp(countOnly: Bool = false) throws -> PlanFigure {
        var snapshot = sample.snapshot
        snapshot.todayTotal = UsageTotals(bytesIn: 1_300 * .megabyte, bytesOut: 0)
        var configuration = sample.configuration
        if countOnly { configuration.pause = Pause(mode: .countOnly) }
        return try #require(sample.digest(snapshot, configuration)).todayFigure(w)
    }

    private func periodFigure(_ change: (inout FilterSnapshot) -> Void = { _ in }) throws -> PlanFigure? {
        var snapshot = sample.snapshot
        change(&snapshot)
        return try #require(sample.digest(snapshot)).periodFigure(w)
    }

    @Test func todayIsWhatIsLeftUntilMidnight() throws {
        let today = try #require(sample.digest()).todayFigure(w)
        #expect(today.left == 400 * .megabyte)
        #expect(today.lines == ["left of 1 GB", "until midnight"])
        #expect(today.spoken == "Today: 600 megabytes used of 1 gigabyte. 400 megabytes left. Resets at midnight.")
        #expect(today.help == "13 GB left for 13 days, so 1 GB a day")
    }

    @Test func aUsedUpDaySaysWhatStopped() throws {
        let over = try usedUp()
        #expect(over.left == 0)
        #expect(over.lines == ["Apps are stopped until midnight.", "Always Allowed apps still work."])
        #expect(
            over.spoken == "Today: 1.3 gigabytes used of 1 gigabyte. 0 megabytes left. Resets at midnight. "
                + "Apps are stopped until midnight. Always Allowed apps still work.")
    }

    @Test func aDayThatOnlyCountsSaysNothingIsBlocked() throws {
        let counted = try usedUp(countOnly: true)
        #expect(counted.lines == ["left of 1 GB.", "Just counting, no app is blocked."])
        #expect(counted.spoken.hasSuffix("Resets at midnight. Just counting, no app is blocked."))
    }

    @Test func thePeriodOfTheConnectedPlanIsWhatIsLeftAndForHowLong() throws {
        let period = try #require(try periodFigure())
        #expect(period.left == 12_400 * .megabyte)
        #expect(period.lines == ["left for 13 days"])
        #expect(
            period.spoken == "This period: 17.6 gigabytes used of 30 gigabytes. 12.4 gigabytes left. "
                + "Started 14 Nov. Renews 14 Dec. In 13 days, today included.")
        #expect(
            period.help == "This period: 17.6 GB used of 30 GB. 12.4 GB left. "
                + "Started 14 Nov. Renews 14 Dec. In 13 days, today included.")
        #expect(try periodFigure { $0.period = nil } == nil)
    }

    @Test func thePeriodsLastDayRenewsTomorrow() throws {
        let period = try #require(try periodFigure { $0.period?.daysLeft = 1 })
        #expect(period.lines == ["left for 1 day"])
        #expect(period.spoken.hasSuffix("Renews 14 Dec. Tomorrow."))
    }

    @Test func morePeriodDataThanThePlanLeavesNothing() throws {
        #expect(try periodFigure { $0.period?.usedBeforeToday = 31 * .gigabyte }?.left == 0)
    }
}
