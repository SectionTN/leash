/// What the scene shows of a day.
public struct DayPicture: Equatable, Sendable {
    public enum Pose: Sendable { case walk, sit, nap, stand }
    /// What the meter shows.
    public enum Face: Sendable { case wifi, offline, unknown }

    /// Today's data by app, the same parts and order as the list under the scene.
    public var parts: [DayPart]
    /// Today's data as a part of the allowance. The dog stops at 1.
    public var used: Double
    /// 0 at midnight, 1 at the next one.
    public var clock: Double
    public var mood: DayMood
    /// A new app waits for an answer.
    public var asks: Bool
    public var pose: Pose
    /// Nil leaves the meter out.
    public var face: Face?

    public init(
        parts: [DayPart] = [], used: Double = 0, clock: Double, mood: DayMood, asks: Bool = false, pose: Pose = .walk,
        face: Face? = .wifi
    ) {
        self.parts = parts
        self.used = used
        self.clock = clock
        self.mood = mood
        self.asks = asks
        self.pose = pose
        self.face = face
    }

    /// The leash ties a dog that walks the day, or sleeps on it.
    public var isTied: Bool { face != nil && (pose == .walk || pose == .nap) }
    /// The sun says the time, so it leaves when the day isn't counted or known.
    public var hasSun: Bool {
        switch mood {
        case .room, .low, .spent, .noPlan: true
        case .paused, .off, .offline, .attention: false
        }
    }

    var isAsleep: Bool { pose == .nap }
    /// Today's data is used up, so the dog pulls on its leash.
    var pulls: Bool { mood == .spent && pose == .walk }
    /// The dog looks up when a new app asks, and when it waits by the meter.
    var isAlert: Bool { asks || pose == .stand }
}
