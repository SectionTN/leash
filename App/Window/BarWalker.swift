import LeashCore
import SwiftUI

/// The dog on the tops of a chart. It walks to the bar it is sent to and sits there, and draws nothing while it sits.
struct BarWalker: View, Equatable {
    /// The bar or the hour the dog is sent to.
    let index: Int
    let roofs: ChartRoofs
    let ground: Double
    let scale: Double
    /// False while the window is in the background, so the dog is placed instead of walking.
    let playing: Bool

    @State private var player = WalkPlayer()
    @State private var runs = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let everyFrame = 1.0 / 60

    private var still: Bool { reduceMotion || !playing || !DogSettings.shared.walks }

    private struct Beat: Equatable {
        let date: Date
        let runs: Bool
    }

    nonisolated static func == (one: BarWalker, other: BarWalker) -> Bool {
        one.index == other.index && one.roofs == other.roofs && one.ground == other.ground
            && one.scale == other.scale && one.playing == other.playing
    }

    var body: some View {
        if DogSettings.shared.shows {
            TimelineView(.animation(minimumInterval: Self.everyFrame, paused: still || !runs)) { frame in
                let walk = player.walk(
                    at: runs ? frame.date : .now, to: index, on: roofs, scale: scale, still: still)
                Canvas { context, _ in
                    let turn = walk.frame.facesLeft ? DogPainter.length * scale : 0
                    // The feet cover the top edge of the bar.
                    var dog = context.moved(walk.frame.x + turn, ground - walk.height + 1)
                    dog.scaleBy(x: walk.frame.facesLeft ? -scale : scale, y: scale)
                    DogPainter.upright(dog, pose: DogPose(walk.frame))
                }
                .onChange(of: Beat(date: frame.date, runs: walk.isMoving), initial: true) { _, beat in
                    runs = beat.runs
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// Keeps the walk from one frame to the next.
@MainActor
private final class WalkPlayer {
    private var walk = BarWalk()
    private var last: Date?

    func walk(at date: Date, to index: Int, on roofs: ChartRoofs, scale: Double, still: Bool) -> BarWalk {
        walk.advance(by: last.map(date.timeIntervalSince) ?? 0, to: index, on: roofs, scale: scale, still: still)
        last = date
        return walk
    }
}
