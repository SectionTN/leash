import Foundation
import Testing

@testable import LeashCore

struct PlanHistoryCacheTests {
    let sample = SampleDay()
    var period: PlanPeriod { sample.plan.period(containing: sample.now, calendar: sample.utc) }
    var stored: UsageHistory {
        let hour = HourUsage(
            start: day("2026-11-20 08:00", sample.utc), totals: UsageTotals(bytesIn: .gigabyte, bytesOut: 0))
        return UsageHistory(hours: [hour], apps: [], firstHour: hour.start)
    }

    @Test @MainActor func theSameDataKeepsItsHistoryAndNewDataReplacesIt() {
        let cache = PlanHistoryCache()
        func history(_ hours: UsageHistory, _ snapshot: FilterSnapshot?, at now: Date) -> PlanHistory {
            cache.history(
                plan: sample.plan, period: period, hours: hours, snapshot: snapshot, now: now, calendar: sample.utc)
        }
        let first = history(stored, sample.snapshot, at: sample.now)
        #expect(history(stored, sample.snapshot, at: sample.now.addingTimeInterval(1)) == first)
        #expect(cache.built == 1)

        var attempted = sample.snapshot
        attempted.blockedAttempts = [:]
        #expect(history(stored, attempted, at: sample.now) == first)
        #expect(cache.built == 1)

        var later = sample.snapshot
        later.todayTotal = UsageTotals(bytesIn: 700 * .megabyte, bytesOut: 0)
        #expect(history(stored, later, at: sample.now).days.last?.bytes == 700 * .megabyte)
        #expect(history(stored, nil, at: sample.now).days.last?.bytes == 0)
        let none = UsageHistory(hours: [], apps: [], firstHour: nil)
        #expect(history(none, nil, at: sample.now).days.allSatisfy { $0.bytes == 0 })
        let tomorrow = history(none, nil, at: sample.now.addingTimeInterval(86_400))
        #expect(tomorrow.days.count == 19)
        #expect(cache.built == 5)
    }
}
