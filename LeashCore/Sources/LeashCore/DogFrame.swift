/// Everything that moves in the scene, at one moment. Every movement is 0 in a scene at rest.
public struct DogFrame: Equatable, Sendable {
    /// The dog's back legs, in points.
    public var x = 0.0
    public var facesLeft = false
    public var sits = false
    /// 0 awake, 1 asleep.
    public var sleep = 0.0
    /// 1 leans into a taut leash.
    public var pull = 0.0
    /// 1 looks up.
    public var alert = 0.0
    public var blinks = false
    /// How many waves stand over the nose, 0 to 2.
    public var waves = 0

    /// The legs on a walk, from -1 to 1.
    public var swing = 0.0
    /// The head on a walk, twice for each swing of the legs.
    public var nod = 0.0
    /// The ear on a walk, a little behind the head.
    public var flap = 0.0
    /// The whole dog, slowly, around a walk.
    public var sway = 0.0
    /// The tail, from -1 to 1.
    public var wag = 0.0
    /// 1 at the top of a breath.
    public var breath = 0.0

    /// 0 at midnight, 1 at the next one.
    public var sun = 0.0
    /// 1 when the sun is out.
    public var sunlight = 0.0
    public var parts: [DayPart] = []

    public init() {}
}
