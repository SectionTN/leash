import Foundation
import Testing

@testable import LeashCore

struct DogWalkTests {
    static let frame = 1.0 / 60

    /// Walks for `seconds` at a steady frame rate.
    func walked(_ walk: DogWalk, toward goal: Double, for seconds: Double, frame: Double = frame) -> DogWalk {
        var walk = walk
        for _ in 0..<Int((seconds / frame).rounded()) { walk.advance(by: frame, toward: goal) }
        return walk
    }

    func isClose(_ first: Double, _ second: Double) -> Bool { abs(first - second) < 0.000_001 }

    @Test func theWalkForwardNeverPasses110PointsASecond() {
        let walk = walked(DogWalk(at: 50), toward: 1_000, for: 1)
        #expect(isClose(walk.position, 160))
        #expect(isClose(walk.pace, 110))
    }

    @Test func theWayBackNeverPasses200PointsASecond() {
        let walk = walked(DogWalk(at: 1_000), toward: 50, for: 1)
        #expect(isClose(walk.position, 800))
        #expect(isClose(walk.pace, 200))
    }

    @Test func theSpeedsCanBeSet() {
        let walk = DogWalk(forward: 420, back: 300)
        #expect(isClose(walked(walk, toward: 5_000, for: 1).position, 420))
        #expect(isClose(walked(walk, toward: -5_000, for: 1).position, -300))
    }

    /// 6.5 points in 0.13 seconds is 50 points a second.
    @Test(arguments: [6.5, -6.5])
    func theDogSlowsDownAsItArrives(distance: Double) {
        var walk = DogWalk(at: 100)
        walk.advance(by: Self.frame, toward: 100 + distance)
        #expect(isClose(walk.pace, 50))
        #expect(isClose(walk.position, 100 + distance / 0.13 * Self.frame))
    }

    @Test(arguments: [250.3, 100.2, 3.7])
    func theDogArrivesExactlyAndSettles(goal: Double) {
        let walk = walked(DogWalk(at: 100), toward: goal, for: 3)
        #expect(walk.position == goal)
        #expect(walk.isSettled)
        #expect(walk.pace == 0)
    }

    @Test func theDogIsNotSettledOnTheWay() {
        var walk = DogWalk(at: 100)
        #expect(walk.isSettled)
        walk.advance(by: Self.frame, toward: 200)
        #expect(!walk.isSettled)
        walk.advance(by: 0, toward: walk.position)
        #expect(walk.isSettled)
    }

    /// At five frames a second, the pace near the end covers more than the distance left.
    @Test(arguments: [0.2, 0.25])
    func slowFramesNeverWalkPastTheGoal(frame: Double) {
        var walk = DogWalk(at: 0)
        var last = 0.0
        for _ in 0..<20 {
            walk.advance(by: frame, toward: 100)
            #expect(walk.position >= last && walk.position <= 100)
            last = walk.position
        }
        #expect(walk.position == 100)
    }

    @Test func theFrameRateDoesNotChangeTheWalk() {
        let slow = walked(DogWalk(), toward: 1_000, for: 2)
        let fast = walked(DogWalk(), toward: 1_000, for: 2, frame: 1 / 120)
        #expect(isClose(slow.position, fast.position))
    }

    @Test(arguments: [0.251, 3, 28_800] as [TimeInterval])
    func aLongGapCountsAsOneFrame(gap: TimeInterval) {
        var walk = DogWalk(at: 100)
        walk.advance(by: gap, toward: 1_000)
        #expect(isClose(walk.position, 100 + 110 * Self.frame))
    }

    @Test func aGapOfAQuarterSecondCountsWhole() {
        var walk = DogWalk(at: 100)
        walk.advance(by: 0.25, toward: 1_000)
        #expect(isClose(walk.position, 127.5))
    }

    /// The clock can be set back while the dog walks.
    @Test(arguments: [0, -0.1, -3_600] as [TimeInterval])
    func noTimeMeansNoStep(gap: TimeInterval) {
        var walk = DogWalk(at: 100)
        walk.advance(by: gap, toward: 1_000)
        #expect(walk.position == 100)
        #expect(!walk.isSettled)
    }

    @Test func aPlacedDogStandsStill() {
        var walk = walked(DogWalk(at: 100), toward: 1_000, for: 1)
        walk.place(at: 400)
        #expect(walk.position == 400)
        #expect(walk.pace == 0)
        #expect(walk.isSettled)
    }
}
