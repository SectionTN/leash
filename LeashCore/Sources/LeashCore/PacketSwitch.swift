import Foundation

/// When the app turns the extension's packet counting on or off. macOS can hold every packet on the Mac if counting
/// is turned off while the filter starts, so off waits until the filter has reported a network with no plan for a while.
public struct PacketSwitch: Sendable {
    public static let settleTime: TimeInterval = 30
    private var awaySince: Date?

    public init() {}

    /// The setting to save, or nil to leave it as it is. A filter that just started doesn't know its network yet.
    public mutating func change(for snapshot: FilterSnapshot, at now: Date) -> Bool? {
        if snapshot.planID != nil {
            awaySince = nil
            return true
        }
        guard snapshot.network != nil else {
            awaySince = nil
            return nil
        }
        let since = awaySince ?? now
        awaySince = since
        return now.timeIntervalSince(since) >= Self.settleTime ? false : nil
    }

    /// The filter may be starting again.
    public mutating func restart() { awaySince = nil }
}
