import Foundation

/// When the app turns the extension's packet counting on or off. macOS can hold every packet on the Mac if counting
/// is turned off while the filter starts, so off waits until the filter has reported a network with no plan for a while.
public struct PacketSwitch: Sendable {
    public static let settleTime: TimeInterval = 30
    /// The app looks every 5 seconds. A longer gap means the Mac slept, so the filter may be starting again.
    static let longestGap: TimeInterval = 15
    private var awaySince: Date?
    private var lastLook: Date?

    public init() {}

    /// The setting to save, or nil to leave it as it is. A filter that just started doesn't know its network yet.
    public mutating func change(for snapshot: FilterSnapshot, at now: Date) -> Bool? {
        if snapshot.planID != nil {
            restart()
            return true
        }
        guard snapshot.network != nil else {
            restart()
            return nil
        }
        if let lastLook, !(0...Self.longestGap).contains(now.timeIntervalSince(lastLook)) { restart() }
        lastLook = now
        let since = awaySince ?? now
        awaySince = since
        return now.timeIntervalSince(since) >= Self.settleTime ? false : nil
    }

    /// The filter may be starting again.
    public mutating func restart() {
        awaySince = nil
        lastLook = nil
    }
}
