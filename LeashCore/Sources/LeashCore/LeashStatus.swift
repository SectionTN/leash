import Foundation

/// The one status the menu bar icon, the popover and the windows all show, so they can't disagree.
public enum LeashStatus: Equatable, Sendable {
    case loading
    case setupNeeded
    case filterOff
    case unreachable
    case paused(Pause)
    case checkingNetwork
    case notConnected
    case unidentified
    case notPlan(NetworkID)
    case onPlan(PlanDigest)

    /// The first true case wins. Filter off comes before unreachable, since a disabled filter can stop the extension.
    /// `name` gives the name the user sees for an app, for the lists that sort by it.
    public init(
        _ inputs: StatusInputs, now: Date, calendar: Calendar, name: (AppKey) -> String = { $0.shortName }
    ) {
        if inputs.extensionPhase != .unknown,
            inputs.extensionPhase.needsFilterRecovery(filterEnabled: inputs.filterEnabled)
        {
            self = .unreachable
        } else if inputs.extensionPhase.isActive == false
            || (inputs.extensionPhase == .checkFailed && inputs.filterConfigured != nil)
            || (inputs.filterConfigured == false && inputs.configuration.plans.isEmpty)
        {
            self = .setupNeeded
        } else if inputs.extensionPhase.isActive == nil || inputs.filterConfigured == nil {
            self = .loading
        } else if !inputs.filterEnabled {
            self = .filterOff
        } else if inputs.reachable == false {
            self = .unreachable
        } else if inputs.reachable == nil {
            self = .loading
        } else if let snapshot = inputs.snapshot {
            self = Self.onNetwork(snapshot, inputs: inputs, now: now, calendar: calendar, name: name)
        } else {
            self = .loading
        }
    }

    /// Leash counts nowhere in these states, so a window says why.
    public var isStopped: Bool {
        switch self {
        case .setupNeeded, .filterOff, .unreachable, .paused: true
        case .loading, .checkingNetwork, .notConnected, .unidentified, .notPlan, .onPlan: false
        }
    }

    private static func onNetwork(
        _ snapshot: FilterSnapshot, inputs: StatusInputs, now: Date, calendar: Calendar,
        name: (AppKey) -> String
    ) -> LeashStatus {
        if let pause = inputs.configuration.activePause(at: now), pause.mode == .full { return .paused(pause) }
        if snapshot.checkingNetwork { return .checkingNetwork }
        guard let network = snapshot.network else { return inputs.connected ? .unidentified : .notConnected }
        guard snapshot.planID != nil else { return .notPlan(network) }
        guard
            let digest = PlanDigest(
                snapshot: snapshot, configuration: inputs.configuration, now: now, calendar: calendar,
                leash: inputs.leash, name: name)
        else { return .loading }
        return .onPlan(digest)
    }

    /// Over the allowance wins over new apps. States differ by shape, never by colour.
    public var glyph: MenuBarGlyph {
        switch self {
        case .setupNeeded, .filterOff, .unreachable: .needsAttention
        case .paused: .off
        case .loading, .checkingNetwork, .notConnected, .unidentified, .notPlan: .idle
        case .onPlan(let digest):
            digest.countOnly
                ? .counting : digest.isOver ? .overAllowance : digest.newAppCount > 0 ? .newApps : .counting
        }
    }

    /// What VoiceOver reads for the menu bar icon.
    public func accessibilityLabel(locale: Locale) -> String {
        switch self {
        case .loading: return "Leash"
        case .setupNeeded: return "Leash, needs setup"
        case .filterOff: return "Leash, off"
        case .unreachable: return "Leash, not responding"
        case .paused: return "Leash, paused"
        case .checkingNetwork: return "Leash, checking this network"
        case .notConnected: return "Leash, not connected"
        case .unidentified: return "Leash, can't identify this network"
        case .notPlan: return "Leash, no data plan here"
        case .onPlan(let digest):
            let left = ByteText.spoken(digest.left, rounding: .down, locale: locale) + " left today"
            // Count-only cuts nothing, so being over or having new apps isn't news there.
            if digest.countOnly { return "Leash, just counting, \(left)" }
            if digest.isOver { return "Leash, today's data is used up" }
            let count = digest.newAppCount
            if count > 0 { return "Leash, \(count) new \(count == 1 ? "app" : "apps") blocked, \(left)" }
            return "Leash, \(left)"
        }
    }
}
