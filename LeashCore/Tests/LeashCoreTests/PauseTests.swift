import Foundation
import Testing

@testable import LeashCore

struct PauseTests {
    @Test func aTimedPauseEndsAtItsTime() {
        let end = Date(timeIntervalSince1970: 1_000)
        let pause = Pause(mode: .full, until: end)
        #expect(pause.isActive(at: end.addingTimeInterval(-1)))
        #expect(!pause.isActive(at: end))
    }

    @Test func anOpenEndedPauseStaysActive() {
        #expect(Pause(mode: .countOnly).isActive(at: .distantFuture))
    }

    @Test func anExpiredPauseIsNotActive() {
        var configuration = FilterConfiguration.empty
        configuration.pause = Pause(mode: .full, until: Date(timeIntervalSince1970: 10))
        #expect(configuration.activePause(at: Date(timeIntervalSince1970: 11)) == nil)
        #expect(configuration.activePause(at: Date(timeIntervalSince1970: 9))?.mode == .full)
    }
}
