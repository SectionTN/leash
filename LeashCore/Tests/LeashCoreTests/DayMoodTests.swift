import Foundation
import Testing

@testable import LeashCore

struct DayMoodTests {
    let sample = SampleDay()

    func digest(used: Bytes, of limit: Bytes = 1_000, countOnly: Bool = false) throws -> PlanDigest {
        var configuration = sample.configuration
        if countOnly { configuration.pause = Pause(mode: .countOnly) }
        var snapshot = sample.snapshot
        snapshot.todayTotal = UsageTotals(bytesIn: used * .megabyte, bytesOut: 0)
        snapshot.todayLimit = limit * .megabyte
        return try #require(sample.digest(snapshot, configuration))
    }

    @Test(
        arguments: [(0, .room), (799, .room), (800, .low), (999, .low), (1_000, .spent), (1_300, .spent)]
            as [(Bytes, DayMood)])
    func theDayRunsLowFromEightyPercentAndIsSpentAtTheAllowance(used: Bytes, mood: DayMood) throws {
        let digest = try digest(used: used)
        #expect(digest.mood == mood)
        #expect(digest.isLow == (mood == .low))
    }

    @Test(arguments: [(799, .room), (800, .low), (1_000, .low), (1_300, .low)] as [(Bytes, DayMood)])
    func countOnlyNeverReadsAsSpent(used: Bytes, mood: DayMood) throws {
        #expect(try digest(used: used, countOnly: true).mood == mood)
    }

    @Test func aDayWithNoAllowanceIsSpent() throws {
        #expect(try digest(used: 0, of: 0).mood == .spent)
        #expect(try !digest(used: 0, of: 0).isLow)
        #expect(try digest(used: 0, of: 0, countOnly: true).mood == .low)
    }

    @Test(arguments: [100, 900, 1_000] as [Bytes])
    func onAPlanTheStatusTakesTheDaysMood(used: Bytes) throws {
        let digest = try digest(used: used)
        #expect(LeashStatus.onPlan(digest).mood == digest.mood)
    }

    @Test func everyOtherStatusHasItsOwnMood() {
        #expect(LeashStatus.paused(Pause(mode: .full)).mood == .paused)
        #expect(LeashStatus.filterOff.mood == .off)
        #expect(LeashStatus.notPlan(sample.network).mood == .noPlan)
        for status: LeashStatus in [.notConnected, .loading, .checkingNetwork, .unidentified] {
            #expect(status.mood == .offline)
        }
        #expect(LeashStatus.unreachable.mood == .attention)
        // Nothing is wrong before setup is done, so it looks like a fresh day.
        #expect(LeashStatus.setupNeeded.mood == .room)
    }

    @Test func onlyAnUnusualDayHasANote() throws {
        #expect(try digest(used: 600).note == nil)
        #expect(try digest(used: 999).note == nil)
        #expect(
            try digest(used: 1_000).note
                == "Apps are stopped until midnight. Always Allowed apps still work.")
        #expect(try digest(used: 600, countOnly: true).note == "Just counting, no app is blocked.")
        #expect(try digest(used: 1_000, countOnly: true).note == "Just counting, no app is blocked.")
    }
}
