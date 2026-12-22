import Foundation

/// One thing the dog does on its own while it has nothing to do: a short burst, then a rest with nothing moving.
public struct DogHabit: Equatable, Sendable {
    /// How long a burst lasts.
    public let length: TimeInterval
    /// The time between two frames of a burst.
    public let frame: TimeInterval
    /// From one start to the next, taken in turn.
    private let gaps: [TimeInterval]
    private var turn = 0
    /// The rest left before the next burst, 0 while one is on.
    public private(set) var wait: TimeInterval
    /// How long the burst has run, nil between two.
    public private(set) var elapsed: TimeInterval?

    public static let blink = DogHabit(length: 0.16, frame: 0.16, gaps: [5.2, 4.3, 6.7, 4.8, 6.1])
    public static let wag = DogHabit(length: 0.8, frame: 1 / 60, gaps: [12.4, 10.3, 13.6, 11.2])
    public static let waves = DogHabit(length: 1.6, frame: 0.13, gaps: [6])
    /// The back rises by a point or two, so eight frames a second already move it less than a pixel at a time.
    public static let breath = DogHabit(length: 3, frame: 1 / 8, gaps: [6])

    private init(length: TimeInterval, frame: TimeInterval, gaps: [TimeInterval]) {
        self.length = length
        self.frame = frame
        self.gaps = gaps
        wait = gaps[0] - length
    }

    /// How far the burst has gone, from 0 to 1.
    public var progress: Double? { elapsed.map { $0 / length } }

    /// How soon the habit needs a frame: the next one of its burst, or the first one after its rest.
    public var next: TimeInterval { elapsed.map { min(frame, length - $0) } ?? wait }

    /// `rested` is how long the dog had nothing to do. Only a free dog starts a burst, and one that began finishes.
    public mutating func advance(by gap: TimeInterval, rested: TimeInterval, free: Bool) {
        if let elapsed {
            let next = elapsed + DogWalk.step(after: gap)
            // Adding frames up can end a hair under the length.
            guard next > length - 0.000_1 else {
                self.elapsed = next
                return
            }
            self.elapsed = nil
            turn = (turn + 1) % gaps.count
            wait = gaps[turn] - length
        } else {
            wait = max(0, wait - max(0, rested))
            // A late frame starts the burst from its beginning.
            if free, wait == 0 { elapsed = 0 }
        }
    }
}
