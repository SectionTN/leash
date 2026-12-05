import Foundation
import Testing

@testable import LeashCore

struct PlanFigureTests {
    let sample = SampleDay()
    let w = Wording(locale: Locale(identifier: "en_GB"), timeZone: TimeZone(identifier: "UTC")!)

    @Test func todayReadsUsedOfTheLimitAndWhatIsLeft() throws {
        let today = try #require(sample.digest()).todayFigure(w)
        #expect(today.value == "600 MB of 1 GB")
        #expect(today.caption == "400 MB left · resets at midnight")
        #expect(today.fraction == 0.6)
        #expect(today.spoken == "Today: 600 megabytes used of 1 gigabyte. 400 megabytes left. Resets at midnight.")
    }

    @Test func aDayOverItsLimitFillsTheBarAndLeavesNothing() throws {
        var snapshot = sample.snapshot
        snapshot.todayTotal = UsageTotals(bytesIn: 1_300 * .megabyte, bytesOut: 0)
        let over = try #require(sample.digest(snapshot)).todayFigure(w)
        #expect(over.value == "1.3 GB of 1 GB")
        #expect(over.caption == "0 MB left · resets at midnight")
        #expect(over.fraction == 1)
        snapshot.todayLimit = 0
        #expect(try #require(sample.digest(snapshot)).todayFigure(w).fraction == 1)
    }

    @Test func thePeriodReadsUsedOfThePlanAndItsStart() throws {
        let digest = try #require(sample.digest())
        let period = try #require(digest.periodFigure(w))
        let fraction = try #require(period.fraction)
        #expect(period.value == "17.6 GB of 30 GB")
        #expect(period.caption == "12.4 GB left · started 14 Nov")
        #expect(abs(fraction - 17.6 / 30) < 0.000_1)
        #expect(
            period.spoken == "This period: 17.6 gigabytes used of 30 gigabytes. 12.4 gigabytes left. Started 14 Nov.")
        var snapshot = sample.snapshot
        snapshot.period = nil
        #expect(try #require(sample.digest(snapshot)).periodFigure(w) == nil)
    }

    @Test func renewalCountsTheDaysLeftTodayIncluded() {
        let renewal = w.renewalFigure(sample.plan, on: sample.now)
        #expect(renewal.value == "14 Dec")
        #expect(renewal.caption == "In 13 days, today included")
        #expect(renewal.fraction == nil)
        #expect(renewal.spoken == "Renews 14 Dec. In 13 days, today included.")
    }

    @Test func thePeriodsLastDayRenewsTomorrow() {
        let renewal = w.renewalFigure(sample.plan, on: day("2026-12-13 09:00", sample.utc))
        #expect(renewal.value == "14 Dec")
        #expect(renewal.caption == "Tomorrow")
        #expect(renewal.spoken == "Renews 14 Dec. Tomorrow.")
    }
}
