import Foundation

/// Only requests created by Leash and still relevant to the current network belong in Notification Center.
public struct DeliveredMoments: Sendable {
    private var targets: [String: MomentTarget] = [:]

    public init() {}

    public var isEmpty: Bool { targets.isEmpty }

    public mutating func record(_ target: MomentTarget, id: String) {
        targets[id] = target
    }

    /// A replacement uses the same identifier, so a delayed removal could erase the newer alert.
    public mutating func obsolete(
        in input: MomentInput, today: CalendarDay, replacing: Set<String> = []
    ) -> [String] {
        let expired = targets.compactMap { id, target in
            replacing.contains(id) || target.isCurrent(in: input, today: today, delivered: true) ? nil : id
        }
        for id in expired { targets[id] = nil }
        return expired
    }
}

extension MomentTarget {
    public func isCurrent(in input: MomentInput, today: CalendarDay) -> Bool {
        isCurrent(in: input, today: today, delivered: false)
    }

    fileprivate func isCurrent(in input: MomentInput, today: CalendarDay, delivered: Bool) -> Bool {
        guard input.enabled.contains(kind), day == nil || day == today else { return false }
        if case .loading = input.status { return true }
        if kind == .stopped { return !input.turnedOffByLeash && StopCause(input.status) != nil }
        if kind == .hotspot {
            guard case .notPlan(let current) = input.status, input.isExpensive, current == network else { return false }
            return !input.configuration.plans.contains { $0.covers(current) }
        }
        guard let plan, input.configuration.plans.contains(where: { $0.id == plan }) else { return false }
        if kind == .appLimit, !matchesAppLimit(in: input.configuration, plan: plan, today: today) { return false }
        // Keep existing warnings until the next snapshot confirms the plan and its usage.
        switch input.status {
        case .checkingNetwork, .unreachable:
            return delivered && (kind == .eightyPercent || kind == .usedUp || kind == .appLimit)
        default: break
        }
        guard case .onPlan(let digest) = input.status, plan == digest.plan.id else { return false }
        switch kind {
        case .eightyPercent:
            return !digest.isOver && digest.limit > 0
                && digest.used >= AllowanceThreshold.eightyPercent.mark(of: digest.limit)
        case .usedUp:
            return !digest.countOnly && digest.isOver
        case .appLimit:
            return !digest.countOnly
        case .newApps:
            let waiting = Set(
                digest.notices.compactMap { notice -> AppKey? in
                    if case .newApp(let key, _) = notice { return key }
                    return nil
                })
            let keys = apps ?? app.map { [$0] } ?? []
            return !keys.isEmpty
                && keys.allSatisfy { waiting.contains($0) && input.configuration.rules[plan]?[$0] == nil }
        case .renewed: return true
        case .hotspot, .stopped: return false
        }
    }
}
