/// Where the dog can stand in a scene, in points from its left edge to the back legs.
public struct DogTrack: Equatable, Sendable {
    /// With nothing used.
    public var start: Double
    /// At the limit, where the leash is taut.
    public var end: Double
    /// Where a dog without a day to walk sits.
    public var sit: Double
    /// Where a dog without a day to walk stands or sleeps.
    public var stand: Double
    /// How wide a whole day is on the path.
    public var width: Double

    public init(start: Double, end: Double, sit: Double, stand: Double, width: Double) {
        self.start = start
        self.end = end
        self.sit = sit
        self.stand = stand
        self.width = width
    }

    public func x(for day: DayPicture) -> Double {
        if day.isTied { return start + min(1, max(0, day.used)) * (end - start) }
        return day.pose == .sit ? sit : stand
    }
}
