import Foundation

/// Which plan the main window shows. It follows the plan the Mac is on until the user picks another one.
public struct PlanSelection: Equatable, Sendable {
    /// The user's pick, nil while the window follows the plan the Mac is on.
    private var picked: UUID?
    /// The plan shown last, kept while the Mac is on no plan so the window doesn't jump.
    private var shown: UUID?

    public init() {}

    /// Picking the plan the Mac is on, or clearing the pick, goes back to following.
    public mutating func pick(_ plan: UUID?, current: UUID?) {
        picked = plan == current ? nil : plan
    }

    /// The plan to show now: the pick while it exists, then the Mac's plan, then the one shown last, then the first.
    public func resolved(plans: [Plan], current: UUID?) -> UUID? {
        [picked, current, shown].compactMap { $0 }.first { id in plans.contains { $0.id == id } } ?? plans.first?.id
    }

    /// Remembers what is shown. A pick that was removed, or that the Mac has joined, follows the Mac again.
    public mutating func settle(plans: [Plan], current: UUID?) {
        if let picked, picked == current || !plans.contains(where: { $0.id == picked }) { self.picked = nil }
        shown = resolved(plans: plans, current: current)
    }
}

/// Where a route into the main window lands: the plan to pick and the plan whose edit sheet opens.
public struct RouteTarget: Equatable, Sendable {
    /// Nil follows the plan the Mac is on.
    public var pick: UUID?
    public var edit: UUID?

    public init(pick: UUID?, edit: UUID? = nil) {
        self.pick = pick
        self.edit = edit
    }

    /// Nil while the route edits the plan the Mac is on and Leash has not answered yet, since that plan is unknown.
    public static func resolve(plan: UUID?, editing: Bool, plans: [Plan], answered: Bool, current: UUID?)
        -> RouteTarget?
    {
        guard editing else { return RouteTarget(pick: plan) }
        guard plan != nil || answered else { return nil }
        let edited = plan ?? current
        return RouteTarget(pick: plan, edit: plans.contains { $0.id == edited } ? edited : nil)
    }
}
