/// What Leash knows about the connection when the updater wants to check or download without being asked.
public struct UpdateNetwork: Equatable, Sendable {
    /// The filter answered, so `onPlan` is real.
    public var planKnown: Bool
    public var onPlan: Bool
    /// At least one data plan is set up.
    public var hasPlans: Bool
    /// macOS marks the connection as costly, as it does for a phone's hotspot.
    public var expensive: Bool
    /// Low Data Mode is on for the connection.
    public var constrained: Bool

    public init(planKnown: Bool, onPlan: Bool, hasPlans: Bool, expensive: Bool, constrained: Bool) {
        self.planKnown = planKnown
        self.onPlan = onPlan
        self.hasPlans = hasPlans
        self.expensive = expensive
        self.constrained = constrained
    }
}

extension UpdateNetwork {
    /// The plan state the popover shows. A pause still knows whether the network it stopped on has a plan.
    public init(
        status: LeashStatus, snapshot: FilterSnapshot?, hasPlans: Bool, pathExpensive: Bool, pathConstrained: Bool
    ) {
        let onPlan: Bool?
        switch status {
        case .onPlan: onPlan = true
        case .notPlan: onPlan = false
        case .paused:
            if let snapshot, !snapshot.checkingNetwork, snapshot.network != nil {
                onPlan = snapshot.planID != nil
            } else {
                onPlan = nil
            }
        default: onPlan = nil
        }
        self.init(
            planKnown: onPlan != nil, onPlan: onPlan ?? false, hasPlans: hasPlans,
            expensive: pathExpensive || snapshot?.isExpensive == true, constrained: pathConstrained)
    }
}

/// The direct download build's update rules, apart from the updater so they can be tested.
public struct UpdateSession: Equatable, Sendable {
    /// The updater is about to quit Leash to install, so that quit needs no question.
    public private(set) var relaunching = false
    /// A scheduled update Leash shows as a reminder instead of the updater's window.
    public private(set) var availableVersion: String?
    /// A check nobody asked for was refused, and runs once the connection allows it.
    public private(set) var refusedCheck = false

    public init() {}

    /// Setup's Done screen switch for automatic checks: the user's flip, else the saved setting, else on.
    public static func setupSwitch(choice: Bool?, saved: Bool?) -> Bool {
        choice ?? saved ?? true
    }

    /// The popover and window ask about automatic checks while no choice is saved and setup can't ask instead.
    public static func asksInBanner(saved: Bool?, status: LeashStatus, setupOpen: Bool) -> Bool {
        saved == nil && status != .loading && status != .setupNeeded && !setupOpen
    }

    /// Checks and downloads nobody asked for never use a data plan, a costly connection or Low Data Mode.
    /// While the filter can't say which network this is, they wait if any plan is set up.
    public static func mayRunUnasked(on network: UpdateNetwork) -> Bool {
        guard !network.expensive, !network.constrained else { return false }
        return network.planKnown ? !network.onPlan : !network.hasPlans
    }

    public mutating func refuseUnaskedCheck() { refusedCheck = true }

    /// Whether to run the refused check now: at most once for each refusal, and only into an idle updater.
    public mutating func retryRefusedCheck(on network: UpdateNetwork, automaticChecks: Bool, sessionRunning: Bool)
        -> Bool
    {
        guard refusedCheck, automaticChecks, !sessionRunning, Self.mayRunUnasked(on: network) else { return false }
        refusedCheck = false
        return true
    }

    public mutating func userStartedCheck() { refusedCheck = false }

    public mutating func willRelaunch() { relaunching = true }

    /// Every update cycle ends here, installed or cancelled, so a cancelled install never skips a later quit's question.
    public mutating func cycleFinished() { relaunching = false }

    public mutating func willShowUpdate(version: String, updaterShowsIt: Bool, userStarted: Bool) {
        availableVersion = updaterShowsIt || userStarted ? nil : version
    }

    public mutating func userAttended() { availableVersion = nil }

    public mutating func sessionWillFinish() { availableVersion = nil }
}
