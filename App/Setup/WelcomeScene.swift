import LeashCore
import SwiftUI

/// The scene that opens setup: the leash writes its name on the way from the meter to the dog. It plays once, then nothing draws.
struct WelcomeScene: View {
    private static let style = DayStage.Style(
        scale: 0.74, band: 30, icon: 0, sunRise: 218, sunRadius: 43, hills: 112, meter: 59.7)
    /// The afternoon, with the sun over the gap between the word and the dog.
    fileprivate static let clock = 0.605

    @State private var opened: Date?
    @State private var plays = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var still: Bool { reduceMotion || !DogSettings.shared.walks }

    var body: some View {
        let showsDog = DogSettings.shared.shows
        TimelineView(.animation(minimumInterval: 1 / 60, paused: still || !plays)) { timeline in
            let frame = frame(at: timeline.date)
            Canvas { context, size in
                WelcomePainter(stage: DayStage(size: size, style: Self.style), frame: frame, showsDog: showsDog)
                    .paint(context)
            }
        }
        .background { DayColour.light }
        .background { DayColour.field(.room) }
        // The title and the text under the scene say what the window is.
        .accessibilityHidden(true)
        .task {
            (opened, plays) = (.now, true)
            try? await Task.sleep(for: .seconds(WelcomeFrame.length))
            if !Task.isCancelled { plays = false }
        }
        // A closed window keeps its views, so the timeline has to stop here. It starts again when the window opens.
        .onDisappear { (opened, plays) = (nil, false) }
    }

    private func frame(at date: Date) -> WelcomeFrame {
        #if DEBUG
            if let seconds = Demo.welcomeSeconds { return WelcomeFrame(at: seconds) }
        #endif
        if still { return .rest }
        guard let opened else { return WelcomeFrame(at: 0) }
        return plays ? WelcomeFrame(at: date.timeIntervalSince(opened)) : .rest
    }
}

/// Draws one moment of the welcome.
@MainActor
private struct WelcomePainter {
    let stage: DayStage
    let frame: WelcomeFrame
    let showsDog: Bool

    private var scale: Double { stage.style.scale }
    /// The dog's back legs.
    private var dogX: Double { stage.size.width - 250 * scale }

    func paint(_ context: GraphicsContext) {
        DayPainter.paintSun(context, on: stage, at: WelcomeScene.clock)
        DayPainter.paintLand(context, on: stage)
        // A gap cut in an earlier piece shows the scene behind the whole layer.
        context.drawLayer(content: paintLeash)
        if showsDog {
            var dog = context.moved(dogX, stage.ground)
            dog.scaleBy(x: scale, y: scale)
            DogPainter.upright(dog, pose: DogPose(frame))
        }
        DayPainter.paintMeter(context, on: stage, face: .wifi)
    }

    private func paintLeash(_ context: inout GraphicsContext) {
        let ring = DogPose.ring(lean: 0)
        let rope = LeashRope(
            from: CGPoint(x: stage.meterX, y: stage.knotY),
            to: showsDog ? CGPoint(x: dogX + ring.x * scale, y: stage.ground + ring.y * scale) : nil,
            room: (stage.meterX + 42 * scale)...(dogX - 56 * scale), ground: stage.ground)
        var eraser = context
        eraser.blendMode = .destinationOut
        for (index, part) in rope.parts(drawn: frame.drawn).enumerated() {
            if index > 0 {
                eraser.stroke(
                    part.gap, with: .color(.black), style: StrokeStyle(lineWidth: rope.width * 1.62, lineJoin: .round))
            }
            context.stroke(part.line, with: .color(.white), style: .round(rope.width))
        }
    }
}

extension DogPose {
    fileprivate init(_ frame: WelcomeFrame) {
        let eye: Eye =
            switch frame.eye {
            case .open: .open
            case .wide: .wide
            case .shut: .shut
            }
        self.init(head: frame.head, ear: frame.ear, tail: frame.tail, bob: frame.bob, eye: eye)
    }
}
