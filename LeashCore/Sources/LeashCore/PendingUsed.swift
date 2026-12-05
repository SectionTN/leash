import Foundation

/// Carrier figures typed before the extension reports their plan. Each is applied by the first snapshot that does.
public struct PendingUsed: Equatable, Sendable {
    /// Long enough for the extension to name a new plan, short enough that the figure is still true.
    public static let lifetime: TimeInterval = 60

    private struct Entry: Equatable, Sendable {
        let used: Bytes
        let typed: Date
    }

    private var entries: [UUID: Entry] = [:]

    public init() {}

    public mutating func hold(_ used: Bytes, for planID: UUID, at now: Date) {
        entries[planID] = Entry(used: used, typed: now)
    }

    /// The figure for the plan the Mac is on, once that plan has a period to correct. Older figures are dropped.
    public mutating func take(onPlan planID: UUID?, hasPeriod: Bool, at now: Date) -> Bytes? {
        entries = entries.filter { now.timeIntervalSince($0.value.typed) < Self.lifetime }
        guard let planID, hasPeriod else { return nil }
        return entries.removeValue(forKey: planID)?.used
    }
}
