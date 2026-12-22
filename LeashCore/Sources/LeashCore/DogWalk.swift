import Foundation

/// The dog's walk along the ground, in points. It slows down as it arrives and stops exactly on its goal.
public struct DogWalk: Equatable, Sendable {
    /// The fastest pace to the right, in points a second.
    public let forward: Double
    /// The fastest pace to the left, in points a second.
    public let back: Double
    public private(set) var position: Double
    /// Points a second over the last step, in either direction.
    public private(set) var pace = 0.0
    private var goal: Double

    /// The distance left takes this long at the pace it sets.
    private static let arrival = 0.13
    /// Closer than this, the next step ends on the goal.
    private static let reach = 0.4

    public init(at position: Double = 0, forward: Double = 110, back: Double = 200) {
        self.position = position
        self.forward = forward
        self.back = back
        goal = position
    }

    public var isSettled: Bool { position == goal }

    /// The time a frame moves things by. After a pause or a sleep it is one frame, so nothing jumps.
    public static func step(after gap: TimeInterval) -> TimeInterval {
        gap > 0.25 ? 1 / 60 : max(0, gap)
    }

    public mutating func advance(by gap: TimeInterval, toward goal: Double) {
        self.goal = goal
        let seconds = Self.step(after: gap)
        let distance = goal - position
        guard abs(distance) >= Self.reach else {
            position = goal
            pace = 0
            return
        }
        let speed = max(-back, min(forward, distance / Self.arrival))
        // A slow frame covers more than the distance left, so the step ends at the goal.
        let step = abs(speed * seconds) < abs(distance) ? speed * seconds : distance
        position += step
        pace = seconds > 0 ? abs(step) / seconds : 0
    }

    /// Puts the dog somewhere without walking there.
    public mutating func place(at position: Double) {
        self.position = position
        goal = position
        pace = 0
    }
}
