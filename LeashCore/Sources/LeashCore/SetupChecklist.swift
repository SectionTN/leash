/// The three steps of setup and where each one stands, for the setup window and the popover.
public struct SetupChecklist: Equatable, Sendable {
    public enum State: Sendable {
        case done, current, later
    }

    public struct Step: Equatable, Sendable, Identifiable {
        public let number: Int
        public let title: String
        public let state: State

        public var id: Int { number }
    }

    public let steps: [Step]

    public var isDone: Bool { steps.allSatisfy { $0.state == .done } }
    public var isUnderWay: Bool { steps.contains { $0.state == .done } }

    public init(
        phase: ExtensionPhase, filterEnabled: Bool, filterHealth: SetupCheck.Health, hasPlan: Bool, skippedPlan: Bool
    ) {
        let needsRecovery = phase.needsFilterRecovery(filterEnabled: filterEnabled)
        let done = [phase == .active, filterHealth == .ok, hasPlan || skippedPlan]
        /// The first step that isn't done is the current one.
        func state(_ index: Int) -> State {
            if done[index] { return .done }
            return done[..<index].allSatisfy { $0 } ? .current : .later
        }
        let filterTitle =
            needsRecovery
            ? "The network filter is on" : filterEnabled ? "Connect to Leash" : "Allow Leash to filter network content"
        steps = [
            Step(
                number: 1,
                title: done[0]
                    ? "The Leash extension is on"
                    : phase == .checkFailed ? "Check the Leash extension" : "Turn on Leash in System Settings",
                state: state(0)),
            Step(
                number: 2, title: done[1] && !needsRecovery ? "The filter is on and responding" : filterTitle,
                state: needsRecovery ? .current : state(1)),
            Step(
                number: 3,
                title: hasPlan ? "Your data plan is added" : skippedPlan ? "Skipped for now" : "Add your data plan",
                state: state(2)),
        ]
    }
}
