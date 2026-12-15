import LeashCore
import Network
import NetworkExtension
import os

private let logger = Logger(subsystem: "me.sectiontn.leash", category: "flows")

/// Decides each flow on the plan network, links it to its app at the first outbound byte, and cuts it on request.
@objc(FilterDataProvider)
final class FilterDataProvider: NEFilterDataProvider, @unchecked Sendable {
    private let engine = Engine.shared
    private let identities = IdentityCache()
    private let watcher = NetworkWatcher { Engine.shared.networkChanged($0) }

    override func startFilter(completionHandler: @escaping (Error?) -> Void) {
        engine.start(
            cut: { [weak self] flow in self?.update(flow, using: .drop(), for: .any) },
            settingsChanged: { [weak self] in self?.applySettings { _ in } })
        watcher.start()
        nonisolated(unsafe) let completion = completionHandler
        applySettings { completion($0) }
    }

    override func stopFilter(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        // The engine stops first, so the last second's bytes still reach the plan the Mac was on.
        engine.stop()
        watcher.stop()
        completionHandler()
    }

    override func handleNewFlow(_ flow: NEFilterFlow) -> NEFilterNewFlowVerdict {
        let onPlan = engine.onPlan.load(ordering: .relaxed)
        let undecided = engine.undecided.load(ordering: .relaxed)
        guard onPlan || undecided, let socket = flow as? NEFilterSocketFlow,
            let token = flow.sourceAppAuditToken ?? flow.sourceProcessAuditToken
        else { return .allow() }
        guard let app = identities.appKey(forAuditToken: token) else {
            let blocking = engine.blocking.load(ordering: .relaxed)
            switch decideUnidentified(onPlan: onPlan, undecided: undecided, blocking: blocking) {
            case .pass:
                return .allow()
            case .drop:
                logger.notice("dropped a flow from pid \(Self.pid(token), privacy: .public), its app is unknown")
                return .drop()
            case .watch:
                // A pause or an unknown plan lets it through, kept with no app so a tick can cut it once blocking is on.
                engine.watching(socket, owner: .unidentified)
                let verdict = NEFilterNewFlowVerdict.allow()
                verdict.shouldReport = true
                return verdict
            }
        }
        // Until the plan is known, every flow is kept so the first tick on a plan can still cut it.
        switch onPlan ? engine.verdict(for: app) : .watch {
        case .pass:
            return .allow()
        case .drop:
            return .drop()
        case .watch:
            engine.watching(socket, owner: .app(app))
            return watch(socket)
        }
    }

    /// The verdict that keeps a flow: it reports its close, and it is bound at its first outbound byte.
    private func watch(_ socket: NEFilterSocketFlow) -> NEFilterNewFlowVerdict {
        // Data filtering stalls QUIC downloads, so a UDP flow that already has its port is bound and allowed now.
        if socket.socketProtocol == IPPROTO_UDP, let key = Self.connectionKey(socket) {
            engine.bound(id: socket.identifier, key: key)
            let verdict = NEFilterNewFlowVerdict.allow()
            verdict.statisticsReportFrequency = .medium
            verdict.shouldReport = true
            return verdict
        }
        let verdict = NEFilterNewFlowVerdict.filterDataVerdict(
            withFilterInbound: false, peekInboundBytes: 0, filterOutbound: true, peekOutboundBytes: 1)
        verdict.statisticsReportFrequency = .medium
        verdict.shouldReport = true
        return verdict
    }

    override func handleOutboundData(
        from flow: NEFilterFlow, readBytesStartOffset offset: Int, readBytes: Data
    ) -> NEFilterDataVerdict {
        if let socket = flow as? NEFilterSocketFlow {
            engine.bound(id: flow.identifier, key: Self.connectionKey(socket))
        }
        let verdict = NEFilterDataVerdict.allow()
        verdict.statisticsReportFrequency = .medium
        return verdict
    }

    override func handle(_ report: NEFilterReport) {
        guard let flow = report.flow else { return }
        switch report.event {
        case .statistics:
            engine.flowTotals(
                flow.identifier, bytesIn: Bytes(report.bytesInboundCount), bytesOut: Bytes(report.bytesOutboundCount))
        case .flowClosed:
            engine.closed(
                flow.identifier,
                final: UsageTotals(bytesIn: Bytes(report.bytesInboundCount), bytesOut: Bytes(report.bytesOutboundCount))
            )
        default:
            break
        }
    }

    /// Local traffic goes straight through, so the data provider never sees it. Unspecified addresses stay filtered,
    /// because an unconnected UDP socket can report them before it sends.
    private func applySettings(_ completion: @escaping @Sendable (Error?) -> Void) {
        let rules: [NEFilterRule] =
            engine.countLocal.load(ordering: .relaxed)
            ? []
            : LocalNetworks.all.filter { !["0.0.0.0", "::"].contains($0.address) }.map { network in
                let rule = NENetworkRule(
                    remoteNetworkEndpoint: .hostPort(host: NWEndpoint.Host(network.address), port: 0),
                    remotePrefix: network.prefix, localNetworkEndpoint: nil, localPrefix: 0, protocol: .any,
                    direction: .any)
                return NEFilterRule(networkRule: rule, action: .allow)
            }
        apply(NEFilterSettings(rules: rules, defaultAction: .filterData), completionHandler: completion)
    }

    private static func pid(_ token: Data) -> Int32 {
        token.count >= 24 ? token.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 20, as: Int32.self) } : -1
    }

    /// TCP by local port and remote, UDP by local port alone. Nil while the socket has no local port.
    private static func connectionKey(_ socket: NEFilterSocketFlow) -> ConnectionKey? {
        guard case .hostPort(_, let localPort)? = socket.localFlowEndpoint, localPort.rawValue != 0 else { return nil }
        switch socket.socketProtocol {
        case IPPROTO_UDP:
            return .udp(localPort: localPort.rawValue)
        case IPPROTO_TCP:
            guard case .hostPort(let host, let remotePort)? = socket.remoteFlowEndpoint else { return nil }
            let bytes: Data? =
                switch host {
                case .ipv4(let address): address.rawValue
                case .ipv6(let address): address.rawValue
                default: nil
                }
            guard let bytes, let remote = IPAddressBits(bytes: bytes) else { return nil }
            return .tcp(localPort: localPort.rawValue, remote: remote, remotePort: remotePort.rawValue)
        default:
            return nil
        }
    }
}
