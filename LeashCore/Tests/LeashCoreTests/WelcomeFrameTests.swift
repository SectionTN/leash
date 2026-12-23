import Foundation
import Testing

@testable import LeashCore

struct WelcomeFrameTests {
    @Test func theLeashWaitsThenRunsOutOnce() {
        #expect(WelcomeFrame(at: 0).drawn == 0)
        #expect(WelcomeFrame(at: 0.35).drawn == 0)
        #expect(abs(WelcomeFrame(at: 1.25).drawn - 0.5) < 0.001)
        #expect(WelcomeFrame(at: 2.15).drawn == 1)
        let steps = stride(from: 0, through: WelcomeFrame.length, by: 1 / 60).map { WelcomeFrame(at: $0).drawn }
        #expect(zip(steps, steps.dropFirst()).allSatisfy { $0 <= $1 })
    }

    @Test func theDogWatchesTheLeashAndWagsWhenItArrives() {
        #expect(WelcomeFrame(at: 1).eye == .wide)
        #expect(WelcomeFrame(at: 0.6).head > 5)
        #expect(WelcomeFrame(at: 2.4).head < -4)
        let wags = stride(from: 2.2, to: 3, by: 1 / 60).map { WelcomeFrame(at: $0).tail }
        #expect(wags.max()! - wags.min()! > 20)
        #expect(WelcomeFrame(at: 4.2).eye == .shut)
        #expect(WelcomeFrame(at: 4.4).eye == .open)
    }

    @Test func everythingComesToRestAndStaysThere() {
        let rest = WelcomeFrame.rest
        #expect(rest.drawn == 1)
        #expect(rest.eye == .open)
        #expect([rest.head, rest.ear, rest.tail, rest.bob] == [0, 0, 0, 0])
        #expect(WelcomeFrame(at: WelcomeFrame.length) == rest)
        #expect(WelcomeFrame(at: 60) == rest)
        let last = WelcomeFrame(at: WelcomeFrame.length - 1 / 60)
        for value in [last.head, last.ear, last.tail, last.bob] { #expect(abs(value) < 0.05) }
    }

    @Test func aClockBehindTheOpeningShowsTheStart() {
        #expect(WelcomeFrame(at: -1) == WelcomeFrame(at: 0))
    }
}
