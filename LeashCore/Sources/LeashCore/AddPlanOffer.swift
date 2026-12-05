/// Whether the network the Mac is on can get a data plan now.
public enum AddPlanOffer: Equatable, Sendable {
    case offered(NetworkID)
    /// Not now, with the reason when one line can say it.
    case notOffered(reason: String?)

    /// `snapshot` is the extension's last answer while it responds, nil otherwise.
    public init(status: LeashStatus, snapshot: FilterSnapshot?, plans: [Plan]) {
        if let network = snapshot?.network {
            let covered = plans.contains { $0.covers(network) }
            self = covered ? .notOffered(reason: "This network has a data plan") : .offered(network)
        } else {
            switch status {
            case .notConnected: self = .notOffered(reason: "You're not connected")
            case .unidentified: self = .notOffered(reason: "Leash can't identify this network")
            default: self = .notOffered(reason: nil)
            }
        }
    }

    public var isOffered: Bool {
        if case .offered = self { true } else { false }
    }

    public var reason: String? {
        if case .notOffered(let reason) = self { reason } else { nil }
    }
}
