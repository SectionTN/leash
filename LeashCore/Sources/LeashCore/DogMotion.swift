import Foundation

/// Moves a scene towards the day it shows, one step at a time, and says when it needs the next one.
public struct DogMotion: Sendable {
    public private(set) var frame = DogFrame()
    /// How soon the scene needs another frame, nil when it needs none until the day changes.
    public private(set) var next: TimeInterval?
    /// Everything has arrived. Only a blink or another habit can move now.
    var isSettled: Bool { pace == .still }

    /// Slow moves look the same at 20 frames a second. A timer can call those, which costs far less than every frame.
    private enum Pace: Comparable {
        case still, slow, full

        var next: TimeInterval? {
            switch self {
            case .still: nil
            case .slow: 1 / 20
            case .full: 1 / 60
            }
        }
    }

    private var pace = Pace.still
    private var shown: (day: DayPicture, track: DogTrack)?
    /// The dog has had nothing to do since the last step.
    private var rests = false

    private var walk = DogWalk()
    /// A walk long enough to see the legs move.
    private var strides = false
    private var gait = 0.0
    private var stride = 0.0
    private var time = 0.0
    /// How much the dog sways. It fades once the dog has arrived.
    private var life = 0.0
    private var asked = 0.0
    private var eager = 0.0
    private var joy = 0.0
    private var pulls = false
    private var tug = 0.0
    /// The path changed enough to see it grow.
    private var grows = false

    private var blink = DogHabit.blink
    private var wag = DogHabit.wag
    private var waving = DogHabit.waves
    private var breath = DogHabit.breath

    /// A change under a point is placed, since it is too small to see it move.
    private static let point = 1.0
    /// Under this many points the dog moves up without a step, and the path has little left to grow.
    private static let shuffle = 3.0
    /// The path never grows slower than this, in points a second, so it arrives instead of creeping.
    private static let slowest = 12.0
    /// A new app gets three rounds of waves at once.
    private static let askingTime = 3.3
    private static let round = 1.1

    public init() {}

    /// The first day shows as it is, and so does every one while `still`.
    public mutating func advance(
        by gap: TimeInterval, on day: DayPicture, track: DogTrack, still: Bool = false, showsDog: Bool = true
    ) {
        // A late frame counts as the one that was due, so two habits never start together after a sleep.
        let rested = rests ? min(max(0, gap), next ?? 0) : 0
        defer {
            shown = (day, track)
            rests = isSettled && !still && showsDog
        }
        if !still, let shown {
            let step = DogWalk.step(after: gap)
            let scenery = stepScenery(by: step, to: day, width: track.width)
            if showsDog {
                if shown.track != track { carry(from: shown.track, to: track, on: shown.day) }
                if shown.day != day { cheer(for: day, after: shown.day) }
                pace = max(scenery, stepDog(by: step, to: day, track: track))
            } else {
                placeDog(on: day, track: track)
                pace = scenery
            }
        } else {
            placeScenery(on: day)
            placeDog(on: day, track: track)
        }
        next = pace.next
        if !still, showsDog { live(by: gap, rested: rested, on: day) }
        pose(on: day)
    }

    // MARK: The sun and the path

    private mutating func placeScenery(on day: DayPicture) {
        frame.sun = day.clock
        frame.sunlight = day.hasSun ? 1 : 0
        frame.parts = day.parts
        grows = false
    }

    private mutating func stepScenery(by step: TimeInterval, to day: DayPicture, width: Double) -> Pace {
        var ease = Ease(step: step)
        ease(&frame.sunlight, to: day.hasSun ? 1 : 0, in: 0.13)
        // The sun only goes back at midnight, and then it starts over.
        if day.clock < frame.sun - 0.5 { frame.sun = day.clock }
        ease(&frame.sun, to: day.clock, in: 0.12, within: Self.point / max(width, 1))
        let path = growPath(by: step, to: day.parts, width: max(width, 1))
        return ease.moves ? .full : path
    }

    /// Parts that are no longer in the day shrink away before they go.
    private mutating func growPath(by step: TimeInterval, to target: [DayPart], width: Double) -> Pace {
        guard frame.parts != target else {
            grows = false
            return .still
        }
        let shares = (0..<max(frame.parts.count, target.count)).map { index in
            (
                from: index < frame.parts.count ? frame.parts[index].share : 0,
                to: index < target.count ? target[index].share : 0
            )
        }
        // Every part moves the ones after it, so the end of a part moves by the sum up to it.
        var moved = 0.0
        let farthest = shares.reduce(0) { farthest, share in
            moved += share.to - share.from
            return max(farthest, abs(moved) * width)
        }
        grows = grows || farthest >= Self.point
        guard grows else {
            frame.parts = target
            return .still
        }
        for (index, share) in shares.enumerated() {
            let left = share.to - share.from
            let eased = abs(left) * (1 - exp(-step / 0.26))
            let grown = min(abs(left), max(eased, Self.slowest * step / width))
            if index >= frame.parts.count { frame.parts.append(target[index]) }
            if index < target.count { frame.parts[index] = target[index] }
            frame.parts[index].share = grown == abs(left) ? share.to : share.from + (left < 0 ? -grown : grown)
        }
        while frame.parts.count > target.count, frame.parts.last?.share == 0 { frame.parts.removeLast() }
        grows = frame.parts != target
        return grows ? farthest > Self.shuffle ? .full : .slow : .still
    }

    // MARK: The dog

    /// Puts the dog where the day ends it, holding itself as it will there.
    private mutating func placeDog(on day: DayPicture, track: DogTrack) {
        var placed = DogMotion()
        placed.walk.place(at: track.x(for: day))
        placed.pulls = day.pulls
        placed.asked = day.asks ? Self.askingTime : 0
        placed.frame.pull = day.pulls ? 1 : 0
        placed.frame.alert = day.isAlert ? 1 : 0
        placed.frame.sleep = day.isAsleep ? 1 : 0
        placed.frame.sits = day.pose == .sit
        (placed.frame.sun, placed.frame.sunlight, placed.frame.parts) = (frame.sun, frame.sunlight, frame.parts)
        placed.grows = grows
        self = placed
    }

    private mutating func stepDog(by step: TimeInterval, to day: DayPicture, track: DogTrack) -> Pace {
        var ease = Ease(step: step)
        let goal = track.x(for: day)
        let away = abs(goal - walk.position)
        if walk.isSettled, away < Self.point { walk.place(at: goal) } else { walk.advance(by: step, toward: goal) }
        if away >= Self.shuffle { strides = true }
        if walk.isSettled { strides = false }
        let left = goal - walk.position
        if left < -40 { frame.facesLeft = true } else if left > -Self.shuffle { frame.facesLeft = false }
        let isThere = abs(left) < Self.shuffle

        time += step
        stride += step * (6 + walk.pace * 0.108)
        ease(&gait, to: strides ? min(1, walk.pace * 0.022) : 0, in: 0.09)
        frame.sits = day.pose == .sit && isThere
        // A dog that has to sleep goes to its place first.
        ease(&frame.sleep, to: day.isAsleep && isThere ? 1 : 0, in: 0.13)

        if day.pulls, isThere, !pulls { tug = 1 }
        pulls = day.pulls && isThere
        tug = max(0, tug - step / 0.52)
        ease(&frame.pull, to: pulls ? 1 : 0, in: 0.11)

        ease(&frame.alert, to: day.isAlert ? 1 : 0, in: 0.15)
        asked = day.asks ? min(Self.askingTime, asked + step) : 0
        let asking = day.asks && asked < Self.askingTime
        ease(&eager, to: asking ? 0.55 : 0, in: 0.15)
        joy = max(0, joy - step / 1.6)

        let isBusy = ease.moves || strides || asking || tug > 0 || joy > 0
        ease(&life, to: isBusy ? 1 : 0, in: 0.25, within: 0.01)
        return isBusy ? .full : life == 0 && walk.isSettled ? .still : .slow
    }

    /// A resized window takes the dog along with its path.
    private mutating func carry(from old: DogTrack, to track: DogTrack, on day: DayPicture) {
        let ratio = old.end > old.start ? (track.end - track.start) / (old.end - old.start) : 0
        walk.place(at: track.x(for: day) + (walk.position - old.x(for: day)) * ratio)
    }

    /// The tail says when a new app got its answer, and when there is more data again.
    private mutating func cheer(for day: DayPicture, after old: DayPicture) {
        guard day.pose == .walk, old.pose == .walk else { return }
        if old.asks && !day.asks || day.used < old.used - 0.02 { joy = 1 }
    }

    /// Habits start only at rest. A dog that pulls neither blinks nor wags, since it holds its eye and its tail.
    private mutating func live(by gap: TimeInterval, rested: TimeInterval, on day: DayPicture) {
        let isFree = isSettled
        if !day.asks { waving = .waves }
        func step(_ habit: inout DogHabit, when wanted: Bool) {
            habit.advance(by: gap, rested: wanted ? rested : 0, free: wanted && isFree)
            if wanted || habit.elapsed != nil { next = min(next ?? habit.next, habit.next) }
        }
        step(&blink, when: !day.isAsleep && !day.pulls)
        step(&wag, when: !day.isAsleep && !day.pulls)
        step(&waving, when: !day.isAsleep && day.asks)
        step(&breath, when: day.isAsleep)
    }

    /// Turns the motion into what the scene draws.
    private mutating func pose(on day: DayPicture) {
        frame.x = walk.position + tug * sin(tug * 13) * 5
        frame.swing = sin(stride) * gait
        frame.nod = sin(stride * 2) * gait
        frame.flap = sin(stride * 2 - 0.9) * gait
        frame.sway = sin(time / 0.9) * life
        frame.wag = sin(time / 0.085) * max(joy, eager)
        if let elapsed = wag.elapsed { frame.wag += sin(elapsed / 0.085) * sin(.pi * elapsed / wag.length) }
        frame.blinks = blink.elapsed != nil
        frame.breath = pow(sin(.pi * (breath.progress ?? 0)), 2)
        frame.waves = day.asks && frame.alert > 0.5 ? waves : 0
    }

    /// Both waves stay drawn between two rounds.
    private var waves: Int {
        guard let played = asked < Self.askingTime ? asked : waving.elapsed else { return 2 }
        let beat = played.truncatingRemainder(dividingBy: Self.round)
        return beat > 0.38 ? 2 : beat > 0.12 ? 1 : 0
    }
}

/// Eases values towards their targets with the same curve at 60 and 120 frames a second.
private struct Ease {
    let step: TimeInterval
    /// A value has not arrived yet.
    private(set) var moves = false

    init(step: TimeInterval) { self.step = step }

    mutating func callAsFunction(
        _ value: inout Double, to target: Double, in seconds: Double, within close: Double = 0.002
    ) {
        value += (target - value) * (1 - exp(-step / seconds))
        if abs(target - value) < close { value = target } else { moves = true }
    }
}
