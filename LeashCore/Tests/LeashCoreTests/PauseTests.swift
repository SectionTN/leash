import Foundation
import Testing

@testable import LeashCore

struct PauseTests {
    @Test func pausingLongerAddsToTheCurrentEnd() {
        let now = Date(timeIntervalSince1970: 10_000)
        let running = Pause(mode: .full, until: now.addingTimeInterval(50 * 60))
        #expect(Pause.full(minutes: 15, after: running, now: now).until == now.addingTimeInterval(65 * 60))
        let over = Pause(mode: .full, until: now.addingTimeInterval(-60))
        #expect(Pause.full(minutes: 15, after: over, now: now).until == now.addingTimeInterval(15 * 60))
        #expect(Pause.full(minutes: 15, after: nil, now: now).until == now.addingTimeInterval(15 * 60))
        #expect(
            Pause.full(minutes: 15, after: Pause(mode: .countOnly), now: now).until == now.addingTimeInterval(15 * 60))
        #expect(Pause.full(minutes: nil, after: running, now: now) == Pause(mode: .full))
    }

    @Test func aTimedPauseEndsAtItsTime() {
        let end = Date(timeIntervalSince1970: 1_000)
        let pause = Pause(mode: .full, until: end)
        #expect(pause.isActive(at: end.addingTimeInterval(-1)))
        #expect(!pause.isActive(at: end))
    }

    @Test func anOpenEndedPauseStaysActive() {
        #expect(Pause(mode: .countOnly).isActive(at: .distantFuture))
    }

    @Test func bytesUsedBeforeAFullPauseStartsStillCount() {
        let used: [AppKey: UsageTotals] = [.named("curl"): UsageTotals(bytesIn: 900, bytesOut: 100)]
        #expect(Pause.counted(used, under: nil) == used)
    }

    @Test func bytesUsedUnderAFullPauseAreDroppedEvenOnceItEnded() {
        let used: [AppKey: UsageTotals] = [.named("curl"): UsageTotals(bytesIn: 900, bytesOut: 100)]
        #expect(Pause.counted(used, under: .full) == [:])
    }

    @Test func bytesUsedUnderCountOnlyCount() {
        let used: [AppKey: UsageTotals] = [.other: UsageTotals(bytesIn: 40, bytesOut: 0)]
        #expect(Pause.counted(used, under: .countOnly) == used)
    }

    @Test func anExpiredPauseIsNotActive() {
        var configuration = FilterConfiguration.empty
        configuration.pause = Pause(mode: .full, until: Date(timeIntervalSince1970: 10))
        #expect(configuration.activePause(at: Date(timeIntervalSince1970: 11)) == nil)
        #expect(configuration.activePause(at: Date(timeIntervalSince1970: 9))?.mode == .full)
    }
}
