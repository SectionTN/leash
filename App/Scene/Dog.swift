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
    /// The height of the sleeping back, where 1 is at rest.
    var breath = 1.0

    /// The collar's ring on a standing dog, from its back legs.
    static func ring(lean: Double, bob: Double = 0) -> CGPoint {
        let turn = lean * .pi / 180
        return CGPoint(x: cos(turn) * 95 + sin(turn) * 74, y: -20 + sin(turn) * 95 - cos(turn) * 74 + bob)
    }
}

extension DogPose {
    init(_ frame: DogFrame) {
        breath = 1 + 0.04 * frame.breath
        guard !frame.sits else {
            sits = true
            head = -6 + frame.sway * 2.5
            tail = frame.wag * 15
            eye = frame.blinks ? .shut : .open
            return
        }
        func leg(_ side: Double, _ hold: Double) -> Double { side * 24 * frame.swing + hold * frame.pull }
        legs = (leg(1, -30), leg(-1, -20), leg(-1, -20), leg(1, -30))
        lean = Self.pulledLean * frame.pull
        bob = -2.4 * abs(frame.swing) + frame.sway * 0.5
        head = -16 * frame.alert - 2 * frame.pull + frame.nod * 1.6 + frame.sway * 1.2
        ear = 18 * frame.alert + 30 * frame.pull + frame.flap * 7
        tail = 22 * frame.alert + 34 * frame.pull + frame.wag * 15 + frame.swing * 6 + frame.sway * 2
        eye = frame.pull > 0.5 ? .strain : frame.blinks ? .shut : frame.alert > 0.5 ? .wide : .open
        waves = frame.waves
    }
}

/// Draws the dog with its back legs at (0, 0) on the ground, facing right. The front legs stand at x = 100.
enum DogPainter {
    /// From the back legs to the front ones.
    static let length = 100.0
    /// From the ground to the top of a sitting dog.
    static let height = 186.0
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
