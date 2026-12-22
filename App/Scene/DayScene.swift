import LeashCore
import SwiftUI

/// What the scene shows of a day.
struct DayPicture: Equatable {
    enum Pose { case walk, sit, nap, stand }

    /// Today's data by app, the same parts and order as the list under the scene.
    var parts: [DayPart] = []
    /// Today's data as a part of the allowance. The dog stops at 1.
    var used = 0.0
    /// 0 at midnight, 1 at the next one.
    var clock: Double
    var mood: DayMood
    /// A new app waits for an answer.
    var asks = false
    var pose = Pose.walk
    /// Nil leaves the meter out.
    var face: MeterPainter.Face? = .wifi

    /// The leash ties a dog that walks the day, or sleeps on it.
    var isTied: Bool { face != nil && (pose == .walk || pose == .nap) }
    var asleep: Bool { pose == .nap }
    /// The sun says the time, so it leaves when the day isn't counted or known.
    var hasSun: Bool {
        switch mood {
        case .room, .low, .spent, .noPlan: true
        case .paused, .off, .offline, .attention: false
        }
    }
}

/// Where things stand in a scene of one size.
struct DayStage: Equatable {
    /// The measures of a scene. The defaults are the popover's.
    struct Style: Equatable {
        /// The size of the dog and the meter.
        var scale = 0.64
        /// Height of the path along the bottom.
        var band = 28.0
        /// Size of an app's icon on the path.
        var icon = 18.0
        /// Whether a part with room says its app and data beside the icon.
        var labels = false
        /// How far the sun stands over the ground at noon.
        var sunRise = 104.0
        var sunRadius = 28.0
        var hills = 94.0
        /// Where the day starts. The rest of the scene runs on under a sidebar.
        var leading = 0.0
        /// From the start of the day to the meter. A dog without a day to walk rests right of it.
        var meter = 35.1
    }

    var size: CGSize
    var style = Style()

    var ground: Double { size.height - style.band }
    /// The width of a whole day.
    var width: Double { max(0, size.width - style.leading) }
    var meterX: Double { style.leading + style.meter }
    /// Where the leash is tied to the meter.
    var knotY: Double { ground - 64 * style.scale }
    /// The dog's back legs with nothing used.
    var start: Double { meterX + 74 * style.scale }
    /// The dog's back legs at the limit, where the leash is taut.
    var end: Double { max(start, size.width - 236 * style.scale) }

    /// The dog's back legs for a day.
    func dogX(_ day: DayPicture) -> Double {
        if day.isTied { return start + min(1, max(0, day.used)) * (end - start) }
        // The middle of the dog, from its back legs.
        let middle = day.pose == .sit ? 55.0 : 90
        return (meterX + size.width) / 2 - middle * style.scale
    }

    var leashLength: Double {
        let ring = DogPose.ring(lean: DogPose.pulledLean)
        return hypot(end + ring.x * style.scale - meterX, ground + ring.y * style.scale - knotY)
    }
}

/// The measures of the main window, all from its height, so the scene never takes the room of the apps.
struct WindowMeasures {
    /// Height of the scene.
    let hero: Double
    /// Size of the big number.
    let number: Double
    /// Top of the number, from the top of the window.
    let top: Double
    let style: DayStage.Style

    static func plan(height: Double) -> WindowMeasures {
        let small = isSmall(height)
        let hero = (height * 0.44).rounded()
        return WindowMeasures(
            hero: hero, number: (hero * (small ? 0.28 : 0.3)).rounded(), top: small ? 60 : 64, band: small ? 32 : 38,
            icon: small ? 20 : 24)
    }

    /// The list under the chart keeps two rows of apps, or one in a small window.
    static func history(height: Double) -> WindowMeasures {
        let small = isSmall(height)
        return WindowMeasures(
            hero: height - (small ? 126 : 206), number: small ? 56 : 84, top: small ? 60 : 64, band: 30, icon: 0)
    }

    private static func isSmall(_ height: Double) -> Bool { height < 600 }

    private init(hero: Double, number: Double, top: Double, band: Double, icon: Double) {
        self.hero = hero
        self.number = number
        self.top = top
        // The height left between the number and the ground.
        let free = hero - band - top - number * 0.84
        // The meter is the tallest thing in the scene, 191 at full size.
        let scale = min(0.78, (free - 8) / 191)
        let sunRadius = min(44, free * 0.23)
        style = DayStage.Style(
            scale: scale, band: band, icon: icon, labels: true, sunRise: free - sunRadius - 5, sunRadius: sunRadius,
            hills: free * 0.62, meter: 30 + 22 * scale)
    }
}

/// A day as a landscape, in its own light. The colour behind it belongs to the card.
struct DayScene: View {
    let day: DayPicture
    var stage = DayStage.Style()
    /// False while the window is in the background, so nothing moves there.
    var playing = true

    var body: some View {
        var day = day
        // The sun moves once a minute, so a clock that ticks every second draws nothing.
        day.clock = (day.clock * 1_440).rounded(.down) / 1_440
        return MovingDay(day: day, style: stage, playing: playing)
            .background { DayColour.light }
            // The card reads the day as one element.
            .accessibilityHidden(true)
    }
}

/// Draws the day while something moves. In between it stands still, until a timer calls the dog's next blink or breath.
private struct MovingDay: View {
    let day: DayPicture
    let style: DayStage.Style
    let playing: Bool

    @State private var player = DogPlayer()
    /// A running timeline costs the same at any frame rate, so it only runs for motion that needs every frame.
    @State private var runs = false
    @State private var calls = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let everyFrame = 1.0 / 60

    private var still: Bool { reduceMotion || !playing || !DogSettings.shared.walks }

    private struct Beat: Equatable {
        let date: Date
        let runs: Bool
    }

    var body: some View {
        let showsDog = DogSettings.shared.shows
        GeometryReader { card in
            let stage = DayStage(size: card.size, style: style)
            TimelineView(.animation(minimumInterval: Self.everyFrame, paused: still || !runs)) { frame in
                let motion = player.motion(
                    at: runs ? frame.date : .now, on: day, stage: stage, still: still, showsDog: showsDog)
                let next = motion.next ?? .infinity
                Canvas { context, _ in
                    DayPainter(stage: stage, day: day, motion: motion, showsDog: showsDog).paint(context)
                }
                .onChange(of: Beat(date: frame.date, runs: next <= Self.everyFrame), initial: true) { _, beat in
                    runs = beat.runs
                }
                .task(id: runs || next == .infinity ? nil : calls) {
                    guard !runs, next < .infinity else { return }
                    try? await Task.sleep(for: .seconds(next))
                    if !Task.isCancelled { calls += 1 }
                }
            }
        }
    }
}
