import Foundation
import Testing

@testable import LeashCore

struct DogMotionTests {
    static let second = 1.0 / 86_400
    /// The popover, and the main window at 960 points without its sidebar.
    static let popover = DogTrack(start: 82, end: 217, sit: 166, stand: 144, width: 368)
    static let window = DogTrack(start: 84, end: 828, sit: 470, stand: 451, width: 960)

    enum Case: CaseIterable {
        case room, asking, low, spent, paused, off, noPlan, offline, unreachable, setupNeeded
    }

    static func day(_ state: Case, used: Double, clock: Double = 0.6) -> DayPicture {
        let parts = used > 0 ? [part(used * 0.75), part(used * 0.25)] : []
        func counted(_ mood: DayMood) -> DayPicture { DayPicture(parts: parts, used: used, clock: clock, mood: mood) }
        switch state {
        case .room: return counted(.room)
        case .asking: return DayPicture(parts: parts, used: used, clock: clock, mood: .room, asks: true)
        case .low: return counted(.low)
        case .spent: return counted(.spent)
        case .paused: return DayPicture(parts: parts, used: used, clock: clock, mood: .paused, pose: .nap)
        case .off: return DayPicture(clock: clock, mood: .off, pose: .nap, face: nil)
        case .noPlan: return DayPicture(clock: clock, mood: .noPlan, pose: .sit, face: nil)
        case .offline: return DayPicture(clock: clock, mood: .offline, pose: .sit, face: .offline)
        case .unreachable: return DayPicture(clock: clock, mood: .attention, pose: .stand, face: .unknown)
        case .setupNeeded: return DayPicture(clock: clock, mood: .room, pose: .stand)
        }
    }

    static func part(_ share: Double) -> DayPart { DayPart(app: nil, bytes: 0, share: share) }

    /// A scene that has just opened on a day.
    static func opened(_ day: DayPicture, track: DogTrack = popover) -> DogMotion {
        var motion = DogMotion()
        motion.advance(by: 0, on: day, track: track)
        return motion
    }

    /// Runs every frame until nothing moves, and returns how many that took.
    @discardableResult
    func settle(_ motion: inout DogMotion, on day: DayPicture, track: DogTrack = popover, limit: Int = 1_200) -> Int {
        for frame in 1...limit {
            motion.advance(by: 1.0 / 60, on: day, track: track)
            if motion.isSettled { return frame }
        }
        Issue.record("still moving after \(limit) frames")
        return limit
    }

    struct Log {
        var frames = 0
        var blinks = 0
        /// Seconds that ended with nothing left to draw until later.
        var pauses = 0
    }

    /// Runs the scene the way the view does: a frame when the motion asks for one, and a new day every second.
    func run(_ motion: inout DogMotion, seconds: Int, track: DogTrack, day: (Int) -> DayPicture) -> Log {
        var log = Log()
        var shut = false
        func step(by gap: Double, on day: DayPicture) {
            motion.advance(by: gap, on: day, track: track)
            log.frames += 1
            if motion.frame.blinks, !shut { log.blinks += 1 }
            shut = motion.frame.blinks
        }
        for second in 0..<seconds {
            var left = 1.0
            while let next = motion.next, max(next, 1.0 / 60) < left {
                left -= max(next, 1.0 / 60)
                step(by: max(next, 1.0 / 60), on: day(second))
            }
            if (motion.next ?? 1) > 0.05 { log.pauses += 1 }
            step(by: left, on: day(second + 1))
        }
        return log
    }

    // MARK: Opening and settling

    @Test(arguments: Case.allCases, [0, 0.05, 0.6, 1])
    func aSettledChangeLooksLikeAFreshOpen(state: Case, used: Double) {
        let day = Self.day(state, used: used)
        let fresh = Self.opened(day)
        #expect(fresh.isSettled)
        for old in Case.allCases {
            var motion = Self.opened(Self.day(old, used: 0.6, clock: 0.2))
            settle(&motion, on: day)
            #expect(motion.frame == fresh.frame, "from \(old)")
        }
    }

    @Test(arguments: Case.allCases, Case.allCases)
    func aChangeInTheMiddleOfAnotherSettlesToo(first: Case, second: Case) {
        var motion = Self.opened(Self.day(.room, used: 0.05))
        for _ in 0..<20 { motion.advance(by: 1.0 / 60, on: Self.day(first, used: 0.9), track: Self.popover) }
        let day = Self.day(second, used: 0.3)
        settle(&motion, on: day)
        #expect(motion.frame == Self.opened(day).frame)
    }

    /// A dog that naps without a plan lies where a fresh open puts it, not where it stood.
    @Test(arguments: [0.05, 0.6, 1])
    func aDogTurnedOffWalksToItsPlaceAndLiesDown(used: Double) {
        var motion = Self.opened(Self.day(.room, used: used))
        let day = Self.day(.off, used: 0)
        settle(&motion, on: day)
        #expect(motion.frame.x == Self.popover.stand)
        #expect(motion.frame.sleep == 1)
    }

    @Test func aDogPausedAtRestLiesDownAtOnce() {
        var motion = Self.opened(Self.day(.room, used: 0.6))
        motion.advance(by: 1.0 / 60, on: Self.day(.paused, used: 0.6), track: Self.popover)
        #expect(motion.frame.sleep > 0)
        #expect(motion.frame.x == Self.popover.x(for: Self.day(.room, used: 0.6)))
    }

    @Test(arguments: Case.allCases)
    func stillShowsTheEndAtOnce(state: Case) {
        let day = Self.day(state, used: 0.9)
        var motion = Self.opened(Self.day(.room, used: 0.05))
        motion.advance(by: 1.0 / 60, on: day, track: Self.popover, still: true)
        #expect(motion.frame == Self.opened(day).frame)
        #expect(motion.next == nil)
    }

    @Test func nothingIsDrawnAgainWhenTheSceneGoesStillOnAnyFrame() {
        let day = Self.day(.room, used: 0.9)
        var motion = Self.opened(Self.day(.room, used: 0.05))
        for _ in 0..<600 {
            motion.advance(by: 1.0 / 60, on: day, track: Self.popover)
            var background = motion
            background.advance(by: 1.0 / 60, on: day, track: Self.popover, still: true)
            #expect(background.next == nil)
        }
        #expect(motion.isSettled)
    }

    @Test func aResizedSceneTakesTheDogAlong() {
        let day = Self.day(.room, used: 0.6)
        var motion = Self.opened(day)
        motion.advance(by: 1.0 / 60, on: day, track: Self.window)
        #expect(motion.isSettled)
        #expect(motion.frame.x == Self.window.x(for: day))
    }

    @Test func theSunStartsOverAtMidnight() {
        var motion = Self.opened(Self.day(.room, used: 0.6, clock: 0.999))
        motion.advance(by: 1.0 / 60, on: Self.day(.room, used: 0, clock: 0), track: Self.popover)
        #expect(motion.frame.sun == 0)
    }

    @Test func theDogTurnsRoundForALongWayBackAndTurnsAgainToRest() {
        var motion = Self.opened(Self.day(.room, used: 1))
        let day = Self.day(.room, used: 0)
        motion.advance(by: 1.0 / 60, on: day, track: Self.popover)
        #expect(motion.frame.facesLeft)
        settle(&motion, on: day)
        #expect(!motion.frame.facesLeft)
    }

    @Test func reachingTheLimitTugsOnceAndOpeningThereDoesNot() {
        let day = Self.day(.spent, used: 1)
        #expect(Self.opened(day).frame.x == Self.popover.end)
        var motion = Self.opened(Self.day(.low, used: 0.95))
        var farthest = 0.0
        for _ in 0..<120 {
            motion.advance(by: 1.0 / 60, on: day, track: Self.popover)
            farthest = max(farthest, abs(motion.frame.x - Self.popover.end) * (motion.frame.pull > 0 ? 1 : 0))
        }
        #expect(farthest > 3.5)
        settle(&motion, on: day)
        #expect(motion.frame.x == Self.popover.end)
        #expect(motion.frame.pull == 1)
    }

    @Test func theTailSaysWhenANewAppGotItsAnswer() {
        var motion = Self.opened(Self.day(.asking, used: 0.6))
        #expect(motion.frame.waves == 2)
        var wags = 0.0
        for _ in 0..<60 {
            motion.advance(by: 1.0 / 60, on: Self.day(.room, used: 0.6), track: Self.popover)
            wags = max(wags, abs(motion.frame.wag))
        }
        #expect(wags > 0.5)
        #expect(motion.frame.waves == 0)
    }

    // MARK: Traffic

    static func traffic(_ megabytes: Double, second: Int) -> DayPicture {
        let used = 0.3 + megabytes * Double(second) / 1_000
        return DayPicture(
            parts: [part(used - 0.05), part(0.05)], used: used, clock: 0.6 + Double(second / 60) / 1_440, mood: .room)
    }

    @Test(arguments: [0.1, 0.5, 2], [popover, window])
    func aLittleTrafficEverySecondLeavesTimeToRest(megabytes: Double, track: DogTrack) {
        var motion = Self.opened(Self.traffic(megabytes, second: 0), track: track)
        let log = run(&motion, seconds: 30, track: track) { Self.traffic(megabytes, second: $0) }
        #expect(log.pauses >= 27)
        #expect(log.blinks >= 4)
        #expect(log.frames < 300)
        settle(&motion, on: Self.traffic(megabytes, second: 30), track: track)
        #expect(motion.frame.x == track.x(for: Self.traffic(megabytes, second: 30)))
        #expect(motion.frame.parts == Self.traffic(megabytes, second: 30).parts)
    }

    @Test func slowMovesAskForFewerFrames() {
        var motion = Self.opened(Self.day(.room, used: 0.2), track: Self.window)
        // Two points of the path, and one and a half of the way.
        motion.advance(by: 1.0 / 60, on: Self.day(.room, used: 0.202), track: Self.window)
        #expect(motion.next == 1.0 / 20)
        let day = Self.day(.room, used: 0.8)
        motion.advance(by: 1.0 / 60, on: day, track: Self.window)
        #expect(motion.next == 1.0 / 60)
        for _ in 0..<1_200 where motion.frame.swing != 0 {
            motion.advance(by: 1.0 / 60, on: day, track: Self.window)
        }
        #expect(motion.frame.swing == 0)
        // Only the sway is left.
        #expect(motion.next == 1.0 / 20)
    }

    /// 0.5 megabytes a second moves the path by a fifth of a point in the popover.
    @Test func aChangeUnderAPointIsPlacedInOneFrame() {
        var motion = Self.opened(Self.traffic(0.5, second: 0))
        let day = Self.traffic(0.5, second: 1)
        motion.advance(by: 1, on: day, track: Self.popover)
        #expect(motion.isSettled)
        #expect(motion.frame.parts == day.parts)
        #expect(motion.frame.x == Self.popover.x(for: day))
    }

    /// Each app grows by less than a point, but the end of the path moves by more than four.
    @Test func smallChangesOfSeveralAppsAddUp() {
        func day(_ points: Double) -> DayPicture {
            let parts = Array(repeating: Self.part(0.1 + points / Self.popover.width), count: 5)
            return DayPicture(parts: parts, used: 0.5, clock: 0.6, mood: .room)
        }
        func end(_ motion: DogMotion) -> Double {
            motion.frame.parts.reduce(0) { $0 + $1.share } * Self.popover.width
        }
        var motion = Self.opened(day(0))
        let start = end(motion)
        motion.advance(by: 1.0 / 60, on: day(0.9), track: Self.popover)
        #expect(end(motion) - start < 1.5)
        #expect(motion.next == 1.0 / 60)
        settle(&motion, on: day(0.9))
        #expect(motion.frame.parts == day(0.9).parts)
    }

    @Test func aShortWayIsWalkedWithoutSteppingOrSwaying() {
        // Two points of the way.
        var motion = Self.opened(Self.day(.room, used: 0.6))
        let day = Self.day(.room, used: 0.6 + 2 / 135)
        var swings = 0.0
        for _ in 0..<30 {
            motion.advance(by: 1.0 / 60, on: day, track: Self.popover)
            swings = max(swings, abs(motion.frame.swing) + abs(motion.frame.sway))
        }
        #expect(motion.isSettled)
        #expect(swings == 0)
    }

    @Test func aRealWalkStepsAndSwaysAndThenStops() {
        var motion = Self.opened(Self.day(.room, used: 0.2))
        let day = Self.day(.room, used: 0.8)
        for _ in 0..<30 { motion.advance(by: 1.0 / 60, on: day, track: Self.popover) }
        #expect(motion.frame.swing != 0)
        #expect(motion.frame.sway != 0)
        #expect(settle(&motion, on: day) < 200)
        #expect(motion.frame.swing == 0)
        #expect(motion.frame.sway == 0)
    }

    // MARK: Rest

    @Test func nothingStartsOnAWalk() {
        var motion = Self.opened(Self.day(.room, used: 0))
        for second in 1...60 {
            // The dog walks up and down without a break.
            let day = Self.day(.room, used: second.isMultiple(of: 2) ? 0.1 : 0.9)
            for _ in 0..<60 {
                motion.advance(by: 1.0 / 60, on: day, track: Self.popover)
                #expect(!motion.frame.blinks)
            }
        }
    }

    /// Time in the background is not rest, so the first frame back starts nothing.
    @Test(arguments: [8, 15, 3_600] as [TimeInterval], [true, false])
    func timeWithoutPlayingIsNotRest(gap: TimeInterval, still: Bool) {
        let day = Self.day(.room, used: 0.6)
        var motion = Self.opened(day)
        motion.advance(by: 1, on: day, track: Self.popover, still: still, showsDog: still)
        motion.advance(by: gap, on: day, track: Self.popover)
        #expect(!motion.frame.blinks)
        #expect(motion.frame.wag == 0)
        #expect(motion.next == DogHabit.blink.wait)
    }

    /// The Mac slept through the night with the scene open.
    @Test func aLateFrameStartsOnlyTheNextHabit() throws {
        let day = Self.day(.room, used: 0.6)
        var motion = Self.opened(day)
        let wait = try #require(motion.next)
        motion.advance(by: 28_800, on: day, track: Self.popover)
        #expect(motion.frame.blinks)
        for _ in 0..<12 { motion.advance(by: 1.0 / 60, on: day, track: Self.popover) }
        #expect(!motion.frame.blinks)
        #expect(motion.frame.wag == 0)
        // The night counts as the one rest that was due, so the tail still waits for the rest of its own.
        var rested = 0.0
        while motion.frame.wag == 0, rested < 60 {
            let gap = try #require(motion.next)
            motion.advance(by: gap, on: day, track: Self.popover)
            rested += gap
        }
        #expect(abs(rested - (DogHabit.wag.wait - wait)) < 0.5)
    }

    @Test func theUsedUpDayHoldsStill() {
        #expect(Self.opened(Self.day(.spent, used: 1)).next == nil)
    }

    @Test func theSleepingDogOnlyBreathes() throws {
        let day = Self.day(.paused, used: 0.6)
        var motion = Self.opened(day)
        var deepest = 0.0
        for _ in 0..<200 {
            motion.advance(by: try #require(motion.next), on: day, track: Self.popover)
            deepest = max(deepest, motion.frame.breath)
            #expect(!motion.frame.blinks && motion.frame.wag == 0)
        }
        #expect(deepest > 0.9 && deepest <= 1)
    }

    @Test func theWavesPlayAgainAndStayDrawnInBetween() throws {
        let day = Self.day(.asking, used: 0.6)
        var motion = Self.opened(day)
        var time = 0.0
        var seen: Set<Int> = []
        while time < 4 {
            #expect(motion.frame.waves == 2)
            let gap = try #require(motion.next)
            time += gap
            motion.advance(by: gap, on: day, track: Self.popover)
        }
        while time < 6 {
            seen.insert(motion.frame.waves)
            let gap = try #require(motion.next)
            time += gap
            motion.advance(by: gap, on: day, track: Self.popover)
        }
        #expect(seen == [0, 1, 2])
    }

    // MARK: A hidden dog

    @Test func aHiddenDogIsPlacedAndNeverPlays() {
        var motion = Self.opened(Self.day(.room, used: 0.05))
        // The path does not change here, so nothing on show moves.
        var day = Self.day(.room, used: 0.05)
        day.used = 0.95
        motion.advance(by: 1.0 / 60, on: day, track: Self.popover, showsDog: false)
        #expect(motion.isSettled)
        #expect(motion.next == nil)
        #expect(motion.frame.x == Self.popover.x(for: day))
    }

    @Test func thePathStillGrowsWithoutTheDog() {
        var motion = Self.opened(Self.day(.room, used: 0.05))
        let day = Self.day(.room, used: 0.95)
        motion.advance(by: 1.0 / 60, on: day, track: Self.popover, showsDog: false)
        #expect(!motion.isSettled)
        #expect(motion.frame.parts[0].share < day.parts[0].share)
        for _ in 0..<180 { motion.advance(by: 1.0 / 60, on: day, track: Self.popover, showsDog: false) }
        #expect(motion.isSettled)
        #expect(motion.frame.parts == day.parts)
    }

    // MARK: Places

    @Test func aTiedDogStandsWhereTodaysUseEnds() {
        let track = Self.popover
        #expect(track.x(for: Self.day(.room, used: 0)) == 82)
        #expect(track.x(for: Self.day(.paused, used: 0.5)) == 149.5)
        #expect(track.x(for: Self.day(.spent, used: 1.3)) == 217)
        #expect(track.x(for: Self.day(.off, used: 0)) == 144)
        #expect(track.x(for: Self.day(.offline, used: 0)) == 166)
    }

    @Test func theLeashNeedsAMeterAndADayToWalk() {
        let tied = Case.allCases.filter { Self.day($0, used: 0.6).isTied }
        #expect(tied == [.room, .asking, .low, .spent, .paused])
        let sunny = Case.allCases.filter { Self.day($0, used: 0.6).hasSun }
        #expect(sunny == [.room, .asking, .low, .spent, .noPlan, .setupNeeded])
    }
}
