import Foundation
import Testing

@testable import LeashCore

struct BarWalkTests {
    static let frame = 1.0 / 60
    /// Ten bars 40 points apart: 50 high, but 120 on the fourth and 80 on the last.
    let roofs = ChartRoofs.bars(
        BarRow(count: 10, width: 400, gap: 3, widest: 96), heights: [50, 50, 50, 120, 50, 50, 50, 50, 50, 80])

    func isClose(_ first: Double, _ second: Double) -> Bool { abs(first - second) < 0.000_001 }

    func placed(on index: Int) -> BarWalk {
        var walk = BarWalk()
        walk.advance(by: 0, to: index, on: roofs, scale: 0.42)
        return walk
    }

    @Test func theDogStartsSittingOnItsBar() {
        let walk = placed(on: 3)
        #expect(walk.frame.sits && !walk.isMoving && !walk.frame.facesLeft)
        #expect(walk.height == 120)
        // The middle of a sitting dog is a third of its length from its back legs.
        #expect(isClose(walk.frame.x, 140 - 33 * 0.42))
    }

    /// A sitting dog covers 65 points behind its middle and 115 before it, at full size.
    @Test func theDogTurnsRoundAtTheRightEndAndStaysInsideTheChart() {
        let last = placed(on: 9)
        #expect(last.frame.sits && last.frame.facesLeft)
        #expect(last.height == 80)
        #expect(isClose(last.frame.x, 400 - 65 * 0.42 - 67 * 0.42))
        let first = placed(on: 0)
        #expect(!first.frame.facesLeft)
        #expect(isClose(first.frame.x, 65 * 0.42 - 33 * 0.42))
    }

    @Test func theDogNeverPasses420PointsASecond() {
        var walk = placed(on: 9)
        var last = walk.frame.x
        var fastest = 0.0
        for _ in 0..<120 {
            walk.advance(by: Self.frame, to: 0, on: roofs, scale: 0.42)
            fastest = max(fastest, abs(walk.frame.x - last) / Self.frame)
            last = walk.frame.x
        }
        #expect(fastest > 419 && fastest < 420.001)
    }

    @Test func theDogWalksOverTheTallestBarAndSitsWhereItArrives() {
        var walk = placed(on: 9)
        var highest = 0.0
        var walked = false
        var frames = 0
        while frames == 0 || walk.isMoving, frames < 600 {
            walk.advance(by: Self.frame, to: 1, on: roofs, scale: 0.42)
            highest = max(highest, walk.height)
            if !walk.frame.sits {
                walked = true
                // On its bar it turns back to the right before it sits.
                #expect(walk.frame.facesLeft == (walk.frame.x > 60 - 33 * 0.42 + 5))
            }
            frames += 1
        }
        #expect(walked)
        #expect(highest > 100)
        #expect(frames < 180)
        #expect(walk.frame.sits && !walk.frame.facesLeft)
        #expect(isClose(walk.frame.x, 60 - 33 * 0.42))
        #expect(walk.height == 50)
        #expect(walk.frame.swing == 0 && walk.frame.nod == 0 && walk.frame.flap == 0)
    }

    @Test func aStillDogJumpsToItsBar() {
        var walk = placed(on: 9)
        walk.advance(by: Self.frame, to: 3, on: roofs, scale: 0.42, still: true)
        #expect(!walk.isMoving && walk.frame.sits)
        #expect(walk.height == 120)
        #expect(isClose(walk.frame.x, 140 - 33 * 0.42))
    }

    @Test func aResizedChartTakesTheDogAlong() {
        var walk = placed(on: 9)
        let wider = ChartRoofs.bars(
            BarRow(count: 10, width: 800, gap: 3, widest: 96), heights: Array(repeating: 60, count: 10))
        walk.advance(by: Self.frame, to: 9, on: wider, scale: 0.42)
        #expect(!walk.isMoving)
        #expect(isClose(walk.frame.x, 760 - 67 * 0.42))
        #expect(walk.height == 60)
    }

    @Test func aBarThatGrowsByLessThanAPointPlacesTheDog() {
        var walk = placed(on: 9)
        let grown = ChartRoofs.bars(
            BarRow(count: 10, width: 400, gap: 3, widest: 96), heights: Array(repeating: 80.5, count: 10))
        walk.advance(by: 1, to: 9, on: grown, scale: 0.42)
        #expect(!walk.isMoving && walk.height == 80.5)
    }
}
