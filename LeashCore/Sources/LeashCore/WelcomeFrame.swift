import Foundation

/// The leash and the dog that open setup, some seconds after the scene appeared. Angles are in degrees.
public struct WelcomeFrame: Equatable, Sendable {
    public enum Eye: Sendable { case open, wide, shut }

    /// When everything has come to rest. The dog's sway is back in the middle at that time.
    public static let length: TimeInterval = 1.8 * .pi
    public static let rest = WelcomeFrame()

    /// How much of the leash has run out of the meter, from 0 to 1.
    public private(set) var drawn = 1.0
    public private(set) var head = 0.0
    public private(set) var ear = 0.0
    public private(set) var tail = 0.0
    /// How far the body moves up and down.
    public private(set) var bob = 0.0
    public private(set) var eye = Eye.open

    private init() {}

    public init(at seconds: TimeInterval) {
        guard seconds < Self.length else { return }
        let time = max(0, seconds)
        // Slow at both ends.
        let half = min(1, max(0, (time - 0.35) / 1.8))
        drawn = half < 0.5 ? 2 * half * half : 1 - pow(2 - 2 * half, 2) / 2
        // The dog watches the leash come until a little after it arrives.
        let watching = time < 2.6 ? 1 - exp(-time / 0.17) : exp((2.6 - time) / 0.17)
        let sway = sin(time / 0.9) * min(1, Self.length - time)
        let joy = time < 2.15 ? 0 : min(1, max(0, 1 - (time - 2.25) / 2.4))
        head = watching * (9 - 15 * drawn) + sway * 1.2
        ear = watching * 8
        tail = watching * 14 + sway * 2 + sin(time / 0.085) * 18 * joy
        bob = sway * 0.5
        eye = watching > 0.5 ? .wide : (4.17..<4.3).contains(time) ? .shut : .open
    }
}
