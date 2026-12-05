import Foundation

extension FilterConfiguration {
    /// One state for several apps of one plan. Each keeps its limit, and nil removes the rule.
    public mutating func setState(_ state: AppState?, for apps: Set<AppKey>, plan planID: UUID) {
        guard holds(planID) else { return }
        for app in apps {
            let limit = rules[planID]?[app]?.dailyLimit
            rules[planID, default: [:]][app] = state.map { AppRule(state: $0, dailyLimit: limit) }
        }
    }

    /// One limit for several apps of one plan. Each keeps its state, and an app without one is allowed up to it.
    public mutating func setLimit(_ limit: Bytes?, for apps: Set<AppKey>, plan planID: UUID) {
        guard holds(planID) else { return }
        for app in apps {
            let state = effectiveRule(for: app, in: rules[planID] ?? [:])?.state ?? .allowed
            rules[planID, default: [:]][app] = AppRule(state: state, dailyLimit: limit)
        }
    }

    /// Extra data for one day, for the whole plan or one app's own limit.
    public mutating func addTopUp(_ bytes: Bytes, plan planID: UUID, app: AppKey?, day: CalendarDay) {
        guard holds(planID) else { return }
        topUps.append(TopUp(planID: planID, day: day, app: app, bytes: bytes))
    }

    /// An edit that names a plan removed since it was offered changes nothing.
    private func holds(_ planID: UUID) -> Bool {
        plans.contains { $0.id == planID }
    }

    /// The plan goes with its app rules and the data added to it.
    public mutating func removePlan(_ planID: UUID) {
        plans.removeAll { $0.id == planID }
        rules[planID] = nil
        topUps.removeAll { $0.planID == planID }
    }

    /// False when another plan has the network, since a network counts toward one plan only.
    @discardableResult
    public mutating func addNetwork(_ network: NetworkID, to planID: UUID) -> Bool {
        guard !plans.contains(where: { $0.id != planID && $0.covers(network) }),
            let index = plans.firstIndex(where: { $0.id == planID })
        else { return false }
        plans[index] = plans[index].with(networks: plans[index].networks.union([network]))
        return true
    }

    /// False for a plan's last network, since a plan with none could never count anything.
    @discardableResult
    public mutating func removeNetwork(_ network: NetworkID, from planID: UUID) -> Bool {
        guard let index = plans.firstIndex(where: { $0.id == planID }), plans[index].networks.contains(network),
            plans[index].networks.count > 1
        else { return false }
        plans[index] = plans[index].with(networks: plans[index].networks.subtracting([network]))
        return true
    }
}
