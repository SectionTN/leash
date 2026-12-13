import Foundation

extension FilterConfiguration {
    /// A rule set while setup was open takes precedence over an earlier selection.
    public func newlyChosen(_ keys: Set<AppKey>, plan id: UUID) -> Set<AppKey> {
        guard plans.contains(where: { $0.id == id }) else { return [] }
        let current = rules[id] ?? [:]
        return keys.filter { effectiveRule(for: $0, in: current) == nil }
    }
}
