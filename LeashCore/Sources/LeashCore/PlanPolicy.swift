import Foundation

/// Refresh the review when the day, the connected plan or a saved plan's revision changes.
public struct PolicyReviewRequest: Equatable, Sendable {
    public let day: CalendarDay
    public let sources: [UUID: PeriodSource]

    public var waiting: Bool { sources.values.contains(.saving) }

    public init(plans: [Plan], snapshot: FilterSnapshot?, now: Date, calendar: Calendar) {
        day = CalendarDay(now, calendar: calendar)
        var sources: [UUID: PeriodSource] = [:]
        for plan in plans {
            sources[plan.id] =
                snapshot?.planID == plan.id
                ? .live : PeriodSource(plan: plan, snapshot: snapshot, now: now, calendar: calendar)
        }
        self.sources = sources
    }
}

extension FilterConfiguration {
    /// The extension used the global choice before it understood per-plan overrides.
    public func policy(for id: UUID?, snapshot: FilterSnapshot? = nil) -> NewAppPolicy {
        guard snapshot?.followsNewAppPolicy != false else { return .block }
        guard let id, snapshot?.followsPlanPolicy != false else { return newApps }
        return plans.first { $0.id == id }?.newApps ?? newApps
    }

    public func unruledUsage(_ usage: [AppUsage], plan: UUID, leash: AppKey?) -> [AppUsage] {
        let rules = rules[plan] ?? [:]
        return usage.filter {
            $0.totals.total > 0 && $0.app != .other && !AppleBasics.essentials.contains($0.app)
                && effectiveRule(for: $0.app, in: rules, leash: leash) == nil
        }.sorted { $0.totals.total > $1.totals.total }
    }

    /// Only promote selections on plans that are actually switching to blocking.
    public mutating func keepAllowed(
        _ selections: [UUID: Set<AppKey>], changingFrom old: FilterConfiguration, snapshot: FilterSnapshot? = nil,
        leash: AppKey?
    ) {
        for (id, chosen) in selections {
            guard old.policy(for: id, snapshot: snapshot) == .allowAndCount,
                policy(for: id, snapshot: snapshot) == .block
            else { continue }
            let keys = newlyChosen(chosen, plan: id, leash: leash).subtracting(AppleBasics.essentials.union([.other]))
            if !keys.isEmpty { setState(.allowed, for: keys, plan: id) }
        }
    }
}
