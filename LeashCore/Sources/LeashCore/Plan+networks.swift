import Foundation

/// One network of a plan, as the plan's edit sheet lists it.
public struct PlanNetworkRow: Hashable, Sendable, Identifiable {
    public let network: NetworkID
    /// "Wi‑Fi".
    public let name: String
    /// "on now", with the router first when another network of the plan has the same name.
    public let detail: String?
    public let isCurrent: Bool
    /// False for the plan's last network.
    public let canRemove: Bool

    public var id: NetworkID { network }
}

extension Plan {
    /// A plan keeps one network at least, since with none it could never count anything.
    public func canRemove(_ network: NetworkID) -> Bool {
        networks.count > 1 && networks.contains(network)
    }

    /// By name, then router, so rows keep their place when the Mac changes network.
    public func networkRows(current: NetworkID?) -> [PlanNetworkRow] {
        let names = networks.map(\.interfaceType.displayName)
        return networks.sorted {
            ($0.interfaceType.displayName, $0.gatewayMAC) < ($1.interfaceType.displayName, $1.gatewayMAC)
        }
        .map { network in
            let name = network.interfaceType.displayName
            let shared = names.count { $0 == name } > 1
            let parts = [shared ? "Router \(network.gatewayMAC)" : nil, network == current ? "on now" : nil]
            let detail = parts.compactMap { $0 }.joined(separator: " · ")
            return PlanNetworkRow(
                network: network, name: name, detail: detail.isEmpty ? nil : detail, isCurrent: network == current,
                canRemove: canRemove(network))
        }
    }
}

extension FilterConfiguration {
    /// The plans a network can join: every plan while none has it, since a network counts toward one plan only.
    public func plans(accepting network: NetworkID) -> [Plan] {
        plans.contains { $0.covers(network) } ? [] : plans
    }
}
