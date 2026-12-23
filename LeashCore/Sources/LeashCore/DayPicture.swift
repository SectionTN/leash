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
    var hasSun: Bool {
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

extension LeashStatus {
    /// What the scene shows in this state. `digest` holds the day from before a pause.
    public func picture(at clock: Double, before digest: PlanDigest? = nil) -> DayPicture {
        func day(_ digest: PlanDigest?, asks: Bool = false, pose: DayPicture.Pose) -> DayPicture {
            DayPicture(
                parts: digest?.path ?? [], used: digest?.usedShare ?? 0, clock: clock, mood: mood, asks: asks,
                pose: pose)
        }
        func waiting(_ pose: DayPicture.Pose, by face: DayPicture.Face?) -> DayPicture {
            DayPicture(clock: clock, mood: mood, pose: pose, face: face)
        }
        return switch self {
        // A used-up day comes before a new app, as in the menu bar icon.
        case .onPlan(let digest): day(digest, asks: digest.newAppCount > 0 && mood != .spent, pose: .walk)
        case .paused: day(digest, pose: .nap)
        case .filterOff: waiting(.nap, by: nil)
        case .notPlan: waiting(.sit, by: nil)
        case .notConnected: waiting(.sit, by: .offline)
        case .loading, .checkingNetwork, .unidentified: waiting(.sit, by: .unknown)
        case .unreachable: waiting(.stand, by: .unknown)
        case .setupNeeded: waiting(.stand, by: .wifi)
        }
    }
}
