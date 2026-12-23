import Foundation

/// The tops of a chart, where the dog walks.
public enum ChartRoofs: Equatable, Sendable {
    /// The heights of the bars so far, in points.
    case bars(BarRow, heights: [Double])
    /// `days` has a slot for each day, and `height` is the height of a byte.
    case line(HourLine, days: BarRow, height: Double)

    private var row: BarRow {
        switch self {
        case .bars(let row, _), .line(_, let row, _): row
        }
    }
    var slot: Double { row.slot }
    var width: Double { row.width }

    /// The middle and the top of a bar or an hour.
    func spot(of index: Int) -> (x: Double, height: Double) {
        switch self {
        case .bars(let row, let heights):
            return (row.middle(of: index), heights.indices.contains(index) ? heights[index] : 0)
        case .line(let line, let days, let height):
            guard line.points.indices.contains(index) else { return (0, 0) }
            let point = line.points[index]
            return (point.place * days.slot, Double(point.hour.totals.total) * height)
        }
    }

    /// The highest top between two points.
    func highest(from start: Double, to end: Double) -> Double {
        switch self {
        case .bars(let row, let heights):
            guard let last = heights.indices.last else { return 0 }
            return heights[min(last, row.index(at: start))...min(last, row.index(at: end))].max() ?? 0
        case .line(let line, let days, let height):
            return Double(line.most(in: start / days.slot...end / days.slot)) * height
        }
    }
}

/// The dog's walk along the tops of a chart. It follows the tallest bar under its feet and sits still where it arrives.
public struct BarWalk: Sendable {
    public private(set) var frame = DogFrame()
    /// How high the dog stands over the ground, in points.
    public private(set) var height = 0.0
    /// Nothing changes until the next goal when this is false.
    public private(set) var isMoving = false

    private var walk = DogWalk(forward: 420, back: 420)
    private var stride = 0.0
    private var gait = 0.0
    /// 0 stands, 1 sits.
    private var sitting = 1.0
    private var shown: (slot: Double, width: Double, scale: Double)?

    /// The middle of a sitting dog, from its back legs, and from its front ones when it faces left, at full size.
    private static let middle = (right: 33.0, left: 67.0)
    /// How far a sitting dog reaches from its middle, to its tail and to its nose.
    private static let reach = (tail: 65.0, nose: 115.0)
    /// The ground its four feet cover, from the back legs.
    private static let feet = (from: -9.0, to: 119.0)
    /// Closer than this the dog has arrived, and only its own bar counts.
    private static let arrival = 5.0

    public init() {}

    /// The first step places the dog, and so does every one while `still` or on a chart of another size.
    public mutating func advance(
        by gap: TimeInterval, to index: Int, on roofs: ChartRoofs, scale: Double, still: Bool = false
    ) {
        let spot = roofs.spot(of: index)
        // The whole dog stays inside the chart. At the right end it turns round, where its nose would pass the edge.
        let turns = spot.x + Self.reach.nose * scale > roofs.width
        let middle = max(Self.reach.tail * scale, min(roofs.width - Self.reach.tail * scale, spot.x))
        let goal = middle - (turns ? Self.middle.left : Self.middle.right) * scale
        guard !still, let shown, shown == (roofs.slot, roofs.width, scale) else {
            shown = (roofs.slot, roofs.width, scale)
            place(at: goal, height: spot.height, facesLeft: turns)
            return
        }
        let step = DogWalk.step(after: gap)
        walk.advance(by: gap, toward: goal)
        let left = goal - walk.position
        let isThere = abs(left) < Self.arrival
        let top =
            isThere
            ? spot.height
            : roofs.highest(from: walk.position + Self.feet.from * scale, to: walk.position + Self.feet.to * scale)

        var ease = Ease(step: step)
        ease(&gait, to: min(1, walk.pace * 0.009), in: 0.08)
        ease(&sitting, to: isThere ? 1 : 0, in: 0.08, within: 0.02)
        // A change under a point is too small to see.
        if abs(top - height) < 1 { height = top } else { ease(&height, to: top, in: 0.075, within: 0.5) }
        stride += walk.pace * step * 0.13
        isMoving = ease.moves || !walk.isSettled

        frame.x = walk.position
        frame.facesLeft = isThere ? turns : left < 0
        frame.sits = sitting > 0.5
        frame.swing = sin(stride) * gait
        frame.nod = sin(stride * 2) * gait
        frame.flap = sin(stride * 2 - 0.9) * gait
    }

    private mutating func place(at goal: Double, height: Double, facesLeft: Bool) {
        walk.place(at: goal)
        self.height = height
        (gait, sitting, isMoving) = (0, 1, false)
        frame = DogFrame()
        frame.x = goal
        frame.sits = true
        frame.facesLeft = facesLeft
    }
}
