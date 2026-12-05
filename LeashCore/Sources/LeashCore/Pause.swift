import Foundation

/// A break the user takes from Leash on every plan: from counting and blocking, or from blocking alone.
public struct Pause: Codable, Hashable, Sendable {
    public enum Mode: String, Codable, Sendable {
        case full, countOnly
    }

    public var mode: Mode
    /// Nil lasts until the user turns Leash back on.
    public var until: Date?

    public init(mode: Mode, until: Date? = nil) {
        self.mode = mode
        self.until = until
    }

    public func isActive(at now: Date) -> Bool {
        until.map { now < $0 } ?? true
    }
}
