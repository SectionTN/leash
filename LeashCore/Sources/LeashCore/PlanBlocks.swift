import Foundation

/// Each plan reports the last time it blocked each app.
public struct PlanBlocks: Sendable {
    private var attempts: [UUID: [AppKey: Date]] = [:]

    public init() {}

    public mutating func noteBlocked(_ app: AppKey, on plan: UUID, at now: Date) {
        attempts[plan, default: [:]][app] = now
    }

    public func attempts(on plan: UUID?) -> [AppKey: Date] {
        plan.flatMap { attempts[$0] } ?? [:]
    }

    /// A new choice only clears the attempts it affects.
    public mutating func reconfigure(from old: FilterConfiguration, to new: FilterConfiguration) {
        let kept = Set(new.plans.map(\.id))
        for id in attempts.keys {
            guard kept.contains(id) else {
                attempts[id] = nil
                continue
            }
            attempts[id] = attempts[id]?.filter { app, _ in
                let state = new.rules[id]?[app]?.state
                return state == old.rules[id]?[app]?.state
                    && (state != nil || old.policy(for: id) == new.policy(for: id))
            }
        }
    }
}
