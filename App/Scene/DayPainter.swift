import LeashCore
import SwiftUI

/// Draws one moment of the scene: the sun, the hills, the ground, the dog on its leash and the path.
@MainActor
struct DayPainter {
    let stage: DayStage
    let day: DayPicture
    let frame: DogFrame
    let showsDog: Bool

    private var style: DayStage.Style { stage.style }
    private var pose: DogPose { DogPose(frame) }

    func paint(_ context: GraphicsContext) {
        var sky = context
        sky.opacity = frame.sunlight
        Self.paintSun(sky, on: stage, at: frame.sun)
        Self.paintLand(context, on: stage)
        if showsDog {
            if day.isTied { paintLeash(context) }
            paintDog(context)
            if let face = day.face { Self.paintMeter(context, on: stage, face: face) }
        }
        // The path comes last, so the dog's shadow stays on the grass.
        paintPath(context)
    }

    /// `clock` is 0 at midnight and 1 at the next one.
    static func paintSun(_ context: GraphicsContext, on stage: DayStage, at clock: Double) {
        let style = stage.style
        let centre = CGPoint(x: stage.size.width * clock, y: stage.ground - style.sunRise * sin(.pi * clock))
        let glow = style.sunRadius * 2.3
        context.fill(
            Path.circle(centre, radius: glow),
            with: .radialGradient(
                Gradient(colors: [.white.opacity(0.3), .white.opacity(0)]), center: centre, startRadius: glow * 0.3,
                endRadius: glow))
        context.dot(centre, radius: style.sunRadius, .white.opacity(0.42))
    }

    /// The hills and the ground, which stay the same all day.
    static func paintLand(_ context: GraphicsContext, on stage: DayStage) {
        let style = stage.style
        /// A point at a part of the width and of the hills' height.
        func at(_ x: Double, _ y: Double) -> CGPoint {
            CGPoint(x: stage.size.width * x, y: stage.ground - style.hills * y)
        }
        let far = Path { p in
            p.move(to: at(0, 0.5))
            p.addCurve(to: at(0.52, 0.46), control1: at(0.16, 0.92), control2: at(0.34, 0.28))
            p.addCurve(to: at(1, 0.62), control1: at(0.7, 0.64), control2: at(0.84, 1.05))
            p.addLine(to: at(1, 0))
            p.addLine(to: at(0, 0))
        }
        let near = Path { p in
            p.move(to: at(0, 0.16))
            p.addCurve(to: at(0.6, 0.3), control1: at(0.2, 0.06), control2: at(0.36, 0.52))
            p.addCurve(to: at(1, 0.26), control1: at(0.84, 0.08), control2: at(0.9, 0.02))
            p.addLine(to: at(1, 0))
            p.addLine(to: at(0, 0))
        }
        context.fill(far, with: .color(.white.opacity(0.16)))
        context.fill(near, with: .color(DayColour.ink.opacity(0.055)))
        let ground = CGRect(x: 0, y: stage.ground, width: stage.size.width, height: style.band)
        context.fill(Path(ground), with: .color(DayColour.ground))
    }

    /// A part with room shows its app's icon, which is why neither the path nor the list needs a colour key.
    private func paintPath(_ context: GraphicsContext) {
        let segments = DayPath.segments(frame.parts, width: stage.size.width, smallest: style.icon + 8)
        for (index, segment) in segments.enumerated() {
            // The gap stands between two parts, so a full path reaches the edge.
            let gap = index < segments.count - 1 ? 2.0 : 0
            let part = CGRect(x: segment.x, y: stage.ground, width: segment.width - gap, height: style.band)
            context.fill(Path(part), with: .color(segment.app == nil ? DayColour.rest : DayColour.part(index)))
            if let app = segment.app { paintLabel(context, app: app, bytes: segment.bytes, in: part) }
        }
    }

    private func paintLabel(_ context: GraphicsContext, app: AppKey, bytes: Bytes, in part: CGRect) {
        let look = AppPresentation.of(app)
        let texts = labels(context, name: look.name, figure: Wording.current.bytes(bytes), room: part.width)
        let inset = texts.isEmpty ? min(8, max(3, (part.width - style.icon) / 2)) : 12
        let icon = CGRect(x: part.minX + inset, y: part.midY - style.icon / 2, width: style.icon, height: style.icon)
        // The images macOS gives have an empty margin of about a tenth on each side.
        let margin = style.icon / 9
        context.draw(Image(nsImage: look.icon), in: icon.insetBy(dx: -margin, dy: -margin))
        var x = icon.maxX + 8
        for text in texts {
            context.draw(text, at: CGPoint(x: x, y: part.midY), anchor: .leading)
            x += text.measure(in: part.size).width + 8
        }
    }

    /// The figure needs 74 points beside the icon and the name 132, or more when they are long.
    private func labels(_ context: GraphicsContext, name: String, figure: String, room: Double)
        -> [GraphicsContext.ResolvedText]
    {
        let room = room - style.icon
        guard style.labels, room > 74 else { return [] }
        let font = Font.system(size: 13)
        let name = context.resolve(Text(name).font(font.weight(.semibold)).foregroundStyle(.white))
        let figure = context.resolve(
            Text(figure).font(font.weight(.medium)).monospacedDigit().foregroundStyle(.white.opacity(0.85)))
        func fits(_ texts: [GraphicsContext.ResolvedText]) -> Bool {
            let any = CGSize(width: Double.infinity, height: style.band)
            return texts.reduce(12) { $0 + 8 + $1.measure(in: any).width } < room
        }
        if room > 132, fits([name, figure]) { return [name, figure] }
        return fits([figure]) ? [figure] : []
    }

    /// The leash hangs by what is left of its length, and lies on the ground where it is too long.
    private func paintLeash(_ context: GraphicsContext) {
        let knot = CGPoint(x: stage.meterX, y: stage.knotY)
        let ring = leashEnd
        let across = ring.x - knot.x
        let down = ring.y - knot.y
        let distance = max(1, hypot(across, down))
        let slack = stage.leashLength / distance - 1
        let sag = slack > 0 ? (slack * 0.375).squareRoot() * distance : 0
        // Short steps keep the bend round in a wide window.
        let steps = max(28, Int(distance / 4))
        let rope = Path { p in
            p.move(to: knot)
            for step in 1...steps {
                let along = Double(step) / Double(steps)
                let hang = 4 * sag * along * (1 - along)
                p.addLine(
                    to: CGPoint(x: knot.x + across * along, y: min(stage.ground - 2, knot.y + down * along + hang)))
            }
        }
        context.stroke(rope, with: .color(.white), style: .round(8 * style.scale))
    }

    /// Where the leash ends: on the ring of the collar, awake or asleep.
    private var leashEnd: CGPoint {
        let awake = DogPose.ring(lean: pose.lean, bob: pose.bob)
        let x = awake.x * (1 - frame.sleep) + 91 * frame.sleep
        let y = awake.y * (1 - frame.sleep) - 11 * frame.sleep
        let along = frame.facesLeft ? DogPainter.length - x : x
        return CGPoint(x: frame.x + along * style.scale, y: stage.ground + y * style.scale)
    }

    /// The meter, with the knot of the leash on its post.
    static func paintMeter(_ context: GraphicsContext, on stage: DayStage, face: MeterPainter.Face) {
        let scale = stage.style.scale
        var meter = context.moved(stage.meterX, stage.ground)
        meter.scaleBy(x: scale * 1.13, y: scale * 1.13)
        MeterPainter.paint(meter, face: face)
        context.dot(CGPoint(x: stage.meterX, y: stage.knotY), radius: 9.4 * scale, .white)
    }

    private func paintDog(_ context: GraphicsContext) {
        let turn = frame.facesLeft ? DogPainter.length * style.scale : 0
        var dog = context.moved(frame.x + turn, stage.ground)
        dog.scaleBy(x: frame.facesLeft ? -style.scale : style.scale, y: style.scale)
        dog.fill(
            Path(ellipseIn: CGRect(x: -32, y: -5, width: 168, height: 10)), with: .color(DayColour.ink.opacity(0.14)))
        let pose = pose
        if frame.sleep < 1 {
            var awake = dog.moved(0, frame.sleep * 26)
            awake.opacity = 1 - frame.sleep
            awake.drawLayer { DogPainter.upright($0, pose: pose) }
        }
        if frame.sleep > 0 {
            var asleep = dog
            asleep.opacity = frame.sleep
            asleep.drawLayer { DogPainter.nap($0, breath: pose.breath) }
        }
    }
}

extension Path {
    static func circle(_ centre: CGPoint, radius: Double) -> Path {
        Path(ellipseIn: CGRect(x: centre.x - radius, y: centre.y - radius, width: radius * 2, height: radius * 2))
    }
}

extension StrokeStyle {
    static func round(_ width: Double) -> StrokeStyle {
        StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
    }
}

extension GraphicsContext {
    func turned(_ degrees: Double, around x: Double, _ y: Double) -> GraphicsContext {
        var copy = moved(x, y)
        copy.rotate(by: .degrees(degrees))
        return copy.moved(-x, -y)
    }

    func moved(_ x: Double, _ y: Double) -> GraphicsContext {
        var copy = self
        copy.translateBy(x: x, y: y)
        return copy
    }

    func line(_ from: CGPoint, _ to: CGPoint, _ colour: Color, width: Double) {
        stroke(Path { $0.addLines([from, to]) }, with: .color(colour), style: .round(width))
    }

    func dot(_ centre: CGPoint, radius: Double, _ colour: Color) {
        fill(Path.circle(centre, radius: radius), with: .color(colour))
    }
}
