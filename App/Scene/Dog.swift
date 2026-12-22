import LeashCore
import SwiftUI

/// How the dog holds itself, in degrees. Zero everywhere is standing still.
struct DogPose {
    enum Eye { case open, wide, strain, shut }

    /// How far the dog leans into a taut leash.
    static let pulledLean = 5.0

    var sits = false
    var head = 0.0
    var ear = 0.0
    var tail = 0.0
    var lean = 0.0
    var bob = 0.0
    /// Near back, far back, near front, far front.
    var legs = (0.0, 0.0, 0.0, 0.0)
    var eye = Eye.open
    /// How many waves stand over the nose, 0 to 2.
    var waves = 0
    var breath = 1.0

    /// The collar's ring on a standing dog, from its back legs.
    static func ring(lean: Double, bob: Double = 0) -> CGPoint {
        let turn = lean * .pi / 180
        return CGPoint(x: cos(turn) * 95 + sin(turn) * 74, y: -20 + sin(turn) * 95 - cos(turn) * 74 + bob)
    }
}

/// Draws the dog with its back legs at (0, 0) on the ground, facing right. The front legs stand at x = 100.
enum DogPainter {
    /// From the back legs to the front ones.
    static let length = 100.0
    private static let ink = DayColour.ink

    static func upright(_ context: GraphicsContext, pose: DogPose) {
        if pose.sits { sit(context, pose: pose) } else { stand(context, pose: pose) }
    }

    private static func stand(_ context: GraphicsContext, pose: DogPose) {
        leg(context, x: 14, turn: pose.legs.1, colour: DayColour.far)
        leg(context.moved(length, 0), x: -8, turn: pose.legs.3, colour: DayColour.far)

        let body = context.turned(pose.lean, around: 0, -20).moved(0, pose.bob)
        body.turned(pose.tail, around: -16, -56).stroke(DogShapes.tail, with: .color(ink), style: .round(11))
        body.fill(DogShapes.body, with: .color(ink))
        let front = body.moved(length, 0)
        front.stroke(DogShapes.neck, with: .color(ink), style: .round(40))
        ring(front, at: CGPoint(x: -5, y: -93))
        front.stroke(DogShapes.collar, with: .color(.white), style: .round(9))
        head(front.moved(35, -119), pose: pose)

        leg(context, x: -2, turn: pose.legs.0, colour: ink)
        leg(context.moved(length, 0), x: 8, turn: pose.legs.2, colour: ink)
    }

    private static func sit(_ context: GraphicsContext, pose: DogPose) {
        context.turned(pose.tail, around: -16, -12).stroke(DogShapes.sitTail, with: .color(ink), style: .round(11))
        context.fill(DogShapes.sitBody, with: .color(ink))
        context.stroke(DogShapes.sitLeg, with: .color(DayColour.far), style: .round(4))
        context.line(CGPoint(x: 2, y: -7.5), CGPoint(x: 28, y: -7.5), ink, width: 15)
        context.line(CGPoint(x: 56, y: -7.5), CGPoint(x: 68, y: -7.5), ink, width: 15)
        ring(context, at: CGPoint(x: 26, y: -118))
        context.stroke(DogShapes.sitCollar, with: .color(.white), style: .round(9))
        head(context.moved(64, -146), pose: pose)
    }

    static func nap(_ context: GraphicsContext, breath: Double) {
        context.stroke(DogShapes.napTail, with: .color(ink), style: .round(11))
        var chest = context
        chest.scaleBy(x: 1, y: breath)
        chest.fill(DogShapes.napBody, with: .color(ink))
        context.line(CGPoint(x: 8, y: -7.5), CGPoint(x: 30, y: -7.5), ink, width: 15)
        let front = context.moved(length, 0)
        front.line(CGPoint(x: 14, y: -24), CGPoint(x: 44, y: -24), ink, width: 26)
        front.line(CGPoint(x: 16, y: -7.5), CGPoint(x: 74, y: -7.5), ink, width: 15)
        front.stroke(DogShapes.napCollar, with: .color(.white), style: .round(9))
        var face = front.moved(38, -44)
        face.rotate(by: .degrees(9))
        head(face, pose: DogPose(ear: 34, eye: .shut))
    }

    private static func leg(_ context: GraphicsContext, x: Double, turn: Double, colour: Color) {
        let leg = context.turned(turn, around: x, -36)
        leg.line(CGPoint(x: x, y: -36), CGPoint(x: x, y: -13), colour, width: 18)
        leg.line(CGPoint(x: x - 1, y: -7.5), CGPoint(x: x + 7, y: -7.5), colour, width: 15)
    }

    private static func ring(_ context: GraphicsContext, at centre: CGPoint) {
        let ring = CGRect(x: centre.x - 6, y: centre.y - 6, width: 12, height: 12)
        context.stroke(Path(ellipseIn: ring), with: .color(.white), lineWidth: 4)
    }

    private static func head(_ context: GraphicsContext, pose: DogPose) {
        var head = context.turned(pose.head, around: -6, 26)
        head.scaleBy(x: 1.13, y: 1.13)
        head.fill(DogShapes.skull, with: .color(ink))
        let nose = CGPoint(x: 67, y: -13)
        head.dot(nose, radius: 7.6, ink)
        switch pose.eye {
        case .open: oval(head, 5.6, 8.6)
        case .wide: oval(head, 7.2, 10.6)
        case .strain: head.stroke(DogShapes.eyeStrain, with: .color(.white), style: .round(4.2))
        case .shut: head.stroke(DogShapes.eyeShut, with: .color(.white), style: .round(4))
        }
        head.turned(pose.ear, around: -8, -26).fill(
            DogShapes.ear,
            with: .linearGradient(
                DayColour.ear, startPoint: CGPoint(x: -36, y: 14), endPoint: CGPoint(x: 10, y: -6)))
        for radius in [20.0, 33].prefix(pose.waves) {
            let wave = Path { p in
                p.addArc(
                    center: nose, radius: radius, startAngle: .degrees(-75), endAngle: .degrees(-15), clockwise: false)
            }
            head.stroke(wave, with: .color(ink), style: .round(6.4))
        }
    }

    private static func oval(_ context: GraphicsContext, _ rx: Double, _ ry: Double) {
        let eye = CGRect(x: 22 - rx, y: -7 - ry, width: rx * 2, height: ry * 2)
        context.turned(-20, around: 22, -7).fill(Path(ellipseIn: eye), with: .color(.white))
    }
}

/// One moment of the scene, stepped towards the day it shows. Every value ends on its target, then nothing moves.
struct DogMotion {
    /// The dog's back legs.
    private(set) var walk = DogWalk()
    private(set) var facesLeft = false
    /// How far the leash pulls the dog back when it reaches the limit.
    private(set) var tugX = 0.0
    private(set) var pose = DogPose()
    /// 0 awake, 1 asleep.
    private(set) var sleep = 0.0
    private(set) var sun = 0.0
    private(set) var sunlight = 0.0
    private(set) var parts: [DayPart] = []
    private(set) var isSettled = true
    /// How soon the scene needs another frame, nil when it needs none until the day changes.
    private(set) var next: TimeInterval?

    private var shown: (day: DayPicture, stage: DayStage)?
    private var time = 0.0
    /// How much the dog sways. It fades once everything has arrived.
    private var life = 0.0
    private var gait = 0.0
    private var stride = 0.0
    private var alert = 0.0
    private var asked = 0.0
    private var eager = 0.0
    private var joy = 0.0
    private var pull = 0.0
    private var pulls = false
    private var tug = 0.0

    private var blink = DogHabit.blink
    private var wag = DogHabit.wag
    private var waving = DogHabit.waves
    private var breath = DogHabit.breath

    /// A new app gets three rounds of waves at once.
    private static let askingTime = 3.3
    private static let round = 1.1

    /// The first day shows as it is, and so does every one while `still`.
    mutating func advance(by gap: TimeInterval, on day: DayPicture, stage: DayStage, still: Bool, showsDog: Bool) {
        defer { shown = (day, stage) }
        guard !still, let shown else {
            settle(on: day, stage: stage)
            if !still, showsDog { live(by: 0, on: day) }
            return
        }
        let step = DogWalk.step(after: gap)
        if shown.stage != stage { carry(from: shown.stage, to: stage, on: shown.day) }
        if shown.day != day { cheer(for: day, after: shown.day) }

        var arrived = true
        /// `1 - exp(-step / seconds)` gives the same curve at 60 and 120 frames a second.
        func ease(_ value: Double, to target: Double, in seconds: Double, within close: Double = 0.002) -> Double {
            let next = value + (target - value) * (1 - exp(-step / seconds))
            guard abs(target - next) >= close else { return target }
            arrived = false
            return next
        }

        time += step
        let goal = day.asleep ? walk.position : stage.dogX(day)
        walk.advance(by: gap, toward: goal)
        let left = goal - walk.position
        if !day.asleep {
            if left < -40 { facesLeft = true } else if left > -3 { facesLeft = false }
        }
        gait = ease(gait, to: min(1, walk.pace * 0.022), in: 0.09)
        stride += step * (6 + walk.pace * 0.108)
        pose.sits = day.pose == .sit && abs(left) < 5

        let atLimit = day.pulls && abs(left) < 3
        if atLimit, !pulls { tug = 1 }
        pulls = atLimit
        tug = max(0, tug - step / 0.52)
        pull = ease(pull, to: pulls ? 1 : 0, in: 0.11)

        alert = ease(alert, to: day.isAlert ? 1 : 0, in: 0.15)
        asked = day.asks ? min(Self.askingTime, asked + step) : 0
        let asking = day.asks && asked < Self.askingTime
        eager = ease(eager, to: asking ? 0.55 : 0, in: 0.15)
        joy = max(0, joy - step / 1.6)

        sleep = ease(sleep, to: day.asleep ? 1 : 0, in: 0.13)
        sunlight = ease(sunlight, to: day.hasSun ? 1 : 0, in: 0.13)
        // The sun only goes back at midnight, and then it starts over. A minute is one step, too small to play.
        sun = day.clock < sun - 0.5 ? day.clock : ease(sun, to: day.clock, in: 0.12, within: 0.001)
        grow(to: day.parts) { ease($0, to: $1, in: 0.26, within: 0.000_2) }

        arrived = arrived && walk.isSettled && tug == 0 && joy == 0 && !asking
        life = ease(life, to: arrived ? 0 : 1, in: 0.25, within: 0.01)
        isSettled = arrived && life == 0
        next = isSettled ? nil : 1 / 60
        if showsDog { live(by: gap, on: day) }
        hold(day)
    }

    /// Habits start only at rest. A dog that pulls neither blinks nor wags, since it holds its eye and its tail.
    private mutating func live(by gap: TimeInterval, on day: DayPicture) {
        let resting = isSettled
        if !day.asks { waving = .waves }
        func step(_ habit: inout DogHabit, when wanted: Bool) {
            habit.advance(by: gap, resting: resting && wanted)
            if wanted || habit.elapsed != nil { next = min(next ?? habit.next, habit.next) }
        }
        step(&blink, when: !day.asleep && !day.pulls)
        step(&wag, when: !day.asleep && !day.pulls)
        step(&waving, when: !day.asleep && day.asks)
        step(&breath, when: day.asleep)
    }

    /// Everything at its end, with nothing playing.
    private mutating func settle(on day: DayPicture, stage: DayStage) {
        self = DogMotion()
        walk.place(at: stage.dogX(day))
        pulls = day.pulls
        pull = pulls ? 1 : 0
        alert = day.isAlert ? 1 : 0
        asked = day.asks ? Self.askingTime : 0
        sleep = day.asleep ? 1 : 0
        sunlight = day.hasSun ? 1 : 0
        sun = day.clock
        parts = day.parts
        pose.sits = day.pose == .sit
        hold(day)
    }

    /// A resized window takes the dog along with its path.
    private mutating func carry(from old: DayStage, to stage: DayStage, on day: DayPicture) {
        let ratio = old.end > old.start ? (stage.end - stage.start) / (old.end - old.start) : 0
        walk.place(at: stage.dogX(day) + (walk.position - old.dogX(day)) * ratio)
    }

    /// The tail says when a new app got its answer, and when there is more data again.
    private mutating func cheer(for day: DayPicture, after old: DayPicture) {
        guard day.pose == .walk, old.pose == .walk else { return }
        if old.asks && !day.asks || day.used < old.used - 0.02 { joy = 1 }
    }

    /// Parts that are no longer in the day shrink away before they go.
    private mutating func grow(to target: [DayPart], ease: (Double, Double) -> Double) {
        for index in 0..<max(parts.count, target.count) {
            let share = ease(
                index < parts.count ? parts[index].share : 0, index < target.count ? target[index].share : 0)
            if index >= parts.count { parts.append(target[index]) }
            if index < target.count { parts[index] = target[index] }
            parts[index].share = share
        }
        while parts.count > target.count, parts.last?.share == 0 { parts.removeLast() }
    }

    private mutating func hold(_ day: DayPicture) {
        let idle = sin(time / 0.9) * life
        let swing = sin(stride) * gait
        func leg(_ side: Double, _ hold: Double) -> Double { side * 24 * swing + hold * pull }
        tugX = tug * sin(tug * 13) * 5
        pose.lean = DogPose.pulledLean * pull
        pose.bob = -2.4 * abs(swing) + idle * 0.5
        pose.legs = (leg(1, -30), leg(-1, -20), leg(-1, -20), leg(1, -30))
        let blinks = blink.elapsed != nil
        let wagging = wag.elapsed.map { sin($0 / 0.085) * 15 * sin(.pi * $0 / wag.length) } ?? 0
        if pose.sits {
            pose.head = -6 + idle * 2.5
            pose.ear = 0
            pose.tail = wagging
            pose.eye = blinks ? .shut : .open
            pose.waves = 0
            return
        }
        pose.head = -16 * alert - 2 * pull + sin(stride * 2) * 1.6 * gait + idle * 1.2
        pose.ear = 18 * alert + 30 * pull + sin(stride * 2 - 0.9) * 7 * gait
        pose.tail =
            22 * alert + 34 * pull + sin(time / 0.085) * 15 * max(joy, eager) + swing * 6 + idle * 2 + wagging
        pose.eye = pull > 0.5 ? .strain : blinks ? .shut : alert > 0.5 ? .wide : .open
        pose.breath = 1 + 0.04 * pow(sin(.pi * (breath.progress ?? 0)), 2)
        pose.waves = day.asks && alert > 0.5 ? waves : 0
    }

    /// Both waves stay drawn between two rounds.
    private var waves: Int {
        guard let played = asked < Self.askingTime ? asked : waving.elapsed else { return 2 }
        let beat = played.truncatingRemainder(dividingBy: Self.round)
        return beat > 0.38 ? 2 : beat > 0.12 ? 1 : 0
    }

    /// Where the leash ends: on the ring of the collar, awake or asleep.
    func collar(on stage: DayStage) -> CGPoint {
        let awake = DogPose.ring(lean: pose.lean, bob: pose.bob)
        let x = awake.x * (1 - sleep) + 91 * sleep
        let y = awake.y * (1 - sleep) - 11 * sleep
        let along = facesLeft ? DogPainter.length - x : x
        return CGPoint(x: walk.position + tugX + along * stage.style.scale, y: stage.ground + y * stage.style.scale)
    }
}

extension DayPicture {
    /// Today's data is used up, so the dog pulls on its leash.
    fileprivate var pulls: Bool { mood == .spent && pose == .walk }
    /// The dog looks up when a new app asks, and when it waits by the meter.
    fileprivate var isAlert: Bool { asks || pose == .stand }
}

/// Keeps a scene's motion from one frame to the next.
@MainActor
final class DogPlayer {
    private var motion = DogMotion()
    private var last: Date?

    func motion(at date: Date, on day: DayPicture, stage: DayStage, still: Bool, showsDog: Bool) -> DogMotion {
        let gap = last.map(date.timeIntervalSince) ?? 0
        motion.advance(by: gap, on: day, stage: stage, still: still, showsDog: showsDog)
        last = date
        return motion
    }
}
