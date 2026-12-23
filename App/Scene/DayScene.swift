import LeashCore
import SwiftUI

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
        /// From the left edge to the meter. A dog without a day to walk rests right of it.
        var meter = 35.1

        /// The strip over a state without a plan, 368 by 150.
        static let strip = Style(
            scale: 0.6, band: 17, icon: 0, sunRise: 94, sunRadius: 26, hills: 50, meter: 32.5)
    }

    var size: CGSize
    var style = Style()

    var ground: Double { size.height - style.band }
    var meterX: Double { style.meter }
    /// Where the leash is tied to the meter.
    var knotY: Double { ground - 64 * style.scale }
    /// The dog's back legs with nothing used.
    var start: Double { meterX + 74 * style.scale }
    /// The dog's back legs at the limit, where the leash is taut.
    var end: Double { max(start, size.width - 236 * style.scale) }

    var track: DogTrack {
        // The middle of the room beside the meter, less the way from the back legs to the middle of the dog.
        let middle = (meterX + size.width) / 2
        return DogTrack(
            start: start, end: end, sit: middle - 55 * style.scale, stand: middle - 90 * style.scale,
            width: size.width)
    }

    var leashLength: Double {
        let ring = DogPose.ring(lean: DogPose.pulledLean)
        return hypot(end + ring.x * style.scale - meterX, ground + ring.y * style.scale - knotY)
    }
}

/// The measures of the main window, from its height, so the scene never takes the room of the apps.
/// Only the numbers also follow the width, since a tall window can be too narrow for them.
struct WindowMeasures {
    /// Too low for the bars of the period.
    let isSmall: Bool
    /// The width makes the number smaller than the height would.
    let isNarrow: Bool
    /// Height of the scene.
    let hero: Double
    /// Size of the big number.
    let number: Double
    /// Size of the number at the other end of the scene.
    let secondNumber: Double
    /// Top of the number, from the top of the scene.
    let top: Double
    let style: DayStage.Style
    /// The height between the number and the ground. A number made smaller by the width leaves it as it is.
    private let free: Double

    static func plan(in room: PageRoom) -> WindowMeasures {
        let small = isSmall(room.height)
        let hero = (room.height * 0.44).rounded()
        return WindowMeasures(
            isSmall: small, hero: hero, number: hero * (small ? 0.28 : 0.3), limit: room.width * 0.118,
            band: small ? 32 : 38,
            icon: small ? 20 : 24, room: room)
    }

    /// The line a large figure stands on, and a title in its place.
    func baseline(of size: Double) -> Double { top + size * 0.76 }

    /// The size of the dog on the bars of History.
    var chartDog: Double { isSmall ? 0.36 : 0.42 }
    /// The height of the tallest bar of History, which leaves room for the dog on top of it.
    var tallestBar: Double { free - 186 * chartDog - 4 }

    /// The list under the chart keeps two rows of apps, or one in a small window.
    static func history(in room: PageRoom) -> WindowMeasures {
        let small = isSmall(room.height)
        return WindowMeasures(
            isSmall: small, hero: room.height - (small ? 126 : 206), number: small ? 56 : 84,
            limit: room.width * 0.14 - 21, band: 30,
            icon: 0, room: room)
    }

    private static func isSmall(_ height: Double) -> Bool { height < 600 }

    /// `number` is its size where the width allows it, and `limit` the largest one that leaves its lines their room.
    private init(
        isSmall: Bool, hero: Double, number: Double, limit: Double, band: Double, icon: Double, room: PageRoom
    ) {
        let top = isSmall ? 60.0 : 64
        self.isSmall = isSmall
        // A scene that starts under the toolbar keeps its lower edge, with everything on it at the same place.
        self.hero = hero - room.toolbar
        self.top = top - room.toolbar
        self.number = min(number, limit).rounded()
        isNarrow = self.number < number.rounded()
        secondNumber = isSmall ? 22 : min(32, room.width * 0.043).rounded()
        free = hero - band - top - number * 0.84
        // The meter is the tallest thing in the scene, 191 at full size.
        let scale = min(0.78, (free - 8) / 191)
        let sunRadius = min(44, free * 0.23)
        style = DayStage.Style(
            scale: scale, band: band, icon: icon, labels: true, sunRise: free - sunRadius - 5, sunRadius: sunRadius,
            hills: free * 0.62, meter: 30 + 22 * scale)
    }

    /// The same scene with the dog and its meter past `share` of the width, right of the words.
    func style(past share: Double, of width: Double, scaled scale: Double = 1) -> DayStage.Style {
        var moved = style
        moved.scale *= scale
        moved.meter = max(moved.meter, width * share)
        return moved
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

/// Keeps a scene's motion from one frame to the next.
@MainActor
private final class DogPlayer {
    private var motion = DogMotion()
    private var last: Date?

    func motion(at date: Date, on day: DayPicture, track: DogTrack, still: Bool, showsDog: Bool) -> DogMotion {
        let gap = last.map(date.timeIntervalSince) ?? 0
        motion.advance(by: gap, on: day, track: track, still: still, showsDog: showsDog)
        last = date
        return motion
    }
}

/// Draws every frame of a quick move. A timer calls the slow moves and the dog's next blink or breath.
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

    /// A timer belongs to one step of the scene, so a new day never waits for the timer of the step before.
    private struct Call: Equatable {
        let number: Int
        let step: Date
    }

    var body: some View {
        let showsDog = DogSettings.shared.shows
        GeometryReader { card in
            let stage = DayStage(size: card.size, style: style)
            TimelineView(.animation(minimumInterval: Self.everyFrame, paused: still || !runs)) { frame in
                let now = runs ? frame.date : .now
                let motion = player.motion(at: now, on: day, track: stage.track, still: still, showsDog: showsDog)
                let next = motion.next ?? .infinity
                Canvas { context, size in
                    // A card changes height in steps this view never sees, and the ground stays at its bottom.
                    let stage = DayStage(size: size, style: style)
                    DayPainter(stage: stage, day: day, frame: motion.frame, showsDog: showsDog).paint(context)
                }
                .onChange(of: Beat(date: frame.date, runs: next <= Self.everyFrame), initial: true) { _, beat in
                    runs = beat.runs
                }
                .task(id: runs || next == .infinity ? nil : Call(number: calls, step: now)) {
                    guard !runs, next < .infinity else { return }
                    try? await Task.sleep(for: .seconds(next))
                    if !Task.isCancelled { calls += 1 }
                }
            }
        }
    }
}
