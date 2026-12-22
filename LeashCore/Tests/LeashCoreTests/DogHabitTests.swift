import Foundation
import Testing

@testable import LeashCore

struct DogHabitTests {
    /// The rest before each burst, and how long each one ran, when every frame comes on time.
    func bursts(_ habit: DogHabit, count: Int, frame: Double = 0.01) -> [(wait: Double, length: Double)] {
        var habit = habit
        return (0..<count).map { _ in
            let wait = habit.wait
            habit.advance(by: wait, rested: wait, free: true)
            #expect(habit.elapsed == 0)
            var length = 0.0
            while habit.elapsed != nil {
                habit.advance(by: frame, rested: frame, free: true)
                length += frame
            }
            return (wait, length)
        }
    }

    func isClose(_ first: Double, _ second: Double) -> Bool { abs(first - second) < 0.011 }

    @Test(
        arguments: [(.blink, 0.16, 4...7), (.wag, 0.8, 10...14), (.waves, 1.6, 6...6), (.breath, 3, 6...6)]
            as [(DogHabit, Double, ClosedRange<Double>)])
    func eachHabitKeepsItsLengthAndItsPace(habit: DogHabit, length: Double, gaps: ClosedRange<Double>) {
        for burst in bursts(habit, count: 12) {
            #expect(isClose(burst.length, length))
            // From one start to the next.
            #expect(gaps.lowerBound - 0.000_1...gaps.upperBound + 0.000_1 ~= burst.wait + length)
        }
    }

    @Test func theGapsRepeatInAFixedOrder() {
        let gaps = bursts(.blink, count: 10).map { $0.wait + 0.16 }
        #expect(zip(gaps, [5.2, 4.3, 6.7, 4.8, 6.1, 5.2, 4.3, 6.7, 4.8, 6.1]).allSatisfy(isClose))
        let wags = bursts(.wag, count: 5).map { $0.wait + 0.8 }
        #expect(zip(wags, [12.4, 10.3, 13.6, 11.2, 12.4]).allSatisfy(isClose))
    }

    @Test func nothingStartsWhileTheDogIsBusy() {
        var habit = DogHabit.blink
        let wait = habit.wait
        for _ in 0..<2_000 { habit.advance(by: 0.016, rested: 0, free: false) }
        #expect(habit.elapsed == nil)
        #expect(habit.wait == wait)
    }

    /// The rest was long enough, but the dog has just begun to walk.
    @Test func aBurstWaitsForAFreeDog() {
        var habit = DogHabit.blink
        habit.advance(by: 10, rested: 10, free: false)
        #expect(habit.elapsed == nil)
        #expect(habit.next == 0)
        habit.advance(by: 0.016, rested: 0, free: true)
        #expect(habit.elapsed == 0)
    }

    @Test func aBurstThatBeganFinishesWhenTheDogGetsBusy() throws {
        var habit = DogHabit.wag
        habit.advance(by: habit.wait, rested: habit.wait, free: true)
        habit.advance(by: 0.2, rested: 0, free: false)
        habit.advance(by: 0.2, rested: 0, free: false)
        #expect(isClose(try #require(habit.progress), 0.5))
        for _ in 0..<2 { habit.advance(by: 0.2, rested: 0, free: false) }
        habit.advance(by: 0.01, rested: 0, free: false)
        #expect(habit.elapsed == nil)
    }

    /// The first frame after the Mac slept, or after the scene stood still, comes late.
    @Test(arguments: [6, 3_600, 28_800] as [TimeInterval])
    func aLateFrameStartsTheBurstFromItsBeginning(gap: TimeInterval) {
        var habit = DogHabit.blink
        habit.advance(by: gap, rested: gap, free: true)
        #expect(habit.progress == 0)
        #expect(habit.next == DogHabit.blink.frame)
    }

    @Test func aLateFrameInABurstCountsAsOne() throws {
        var habit = DogHabit.breath
        habit.advance(by: 60, rested: 60, free: true)
        habit.advance(by: 3_600, rested: 3_600, free: true)
        #expect(isClose(try #require(habit.elapsed), 1.0 / 60))
    }

    /// Another habit can wake the scene in the middle of a blink.
    @Test func aBurstAsksForItsLastFrameWhereItEnds() {
        var habit = DogHabit.blink
        habit.advance(by: 60, rested: 60, free: true)
        habit.advance(by: 0.13, rested: 0.13, free: true)
        #expect(isClose(habit.next, 0.03))
        habit.advance(by: habit.next, rested: habit.next, free: true)
        #expect(habit.elapsed == nil)
    }

    @Test func theWaitCountsDownWithTheRest() {
        var habit = DogHabit.waves
        habit.advance(by: 1.5, rested: 1.5, free: true)
        habit.advance(by: -10, rested: -10, free: true)
        #expect(isClose(habit.wait, 2.9))
        #expect(habit.next == habit.wait)
        #expect(habit.progress == nil)
    }
}
