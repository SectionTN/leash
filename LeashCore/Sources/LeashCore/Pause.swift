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

    /// A full pause for some minutes, counted from the end of a timed pause still running so it never ends earlier. Nil minutes is open-ended.
    public static func full(minutes: Double?, after current: Pause?, now: Date) -> Pause {
        guard let minutes else { return Pause(mode: .full) }
        let running = current.flatMap { $0.mode == .full ? $0.until : nil }
        return Pause(mode: .full, until: max(running ?? now, now).addingTimeInterval(minutes * 60))
    }

    public func isActive(at now: Date) -> Bool {
        until.map { now < $0 } ?? true
    }

    /// The part of a drain that counts. Bytes follow the mode they were used under, whatever the mode is by now.
    public static func counted(_ drained: [AppKey: UsageTotals], under mode: Mode?) -> [AppKey: UsageTotals] {
        mode == .full ? [:] : drained
    }
}
