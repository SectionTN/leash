import Foundation
import Synchronization

public typealias FlowID = UUID

/// Joins packet counts to the apps that own their connections, in whatever order packets, links and closes arrive.
public struct TrafficMeter: Sendable {
    /// True while the packet provider runs. Statistics never count then, so relayed traffic isn't charged twice.
    public var packetsActive = false

    private let linkGrace: TimeInterval
    private let closeGrace: TimeInterval
    private let idleEviction: TimeInterval
    private var connections: [ConnectionKey: Connection] = [:]
    private var flows: [FlowID: FlowState] = [:]
    private var closedBeforeLink: [FlowID: Date] = [:]
    private var pending: [AppKey: UsageTotals] = [:]

    public init(linkGrace: TimeInterval = 5, closeGrace: TimeInterval = 10, idleEviction: TimeInterval = 120) {
        self.linkGrace = linkGrace
        self.closeGrace = closeGrace
        self.idleEviction = idleEviction
    }

    public mutating func record(_ packet: PacketInfo, at date: Date) {
        let bytes = Self.totals(packet)
        guard let key = ConnectionKey(packet) else {
            credit(.other, bytes)
            return
        }
        var connection = connections[key] ?? Connection(firstSeen: date)
        if let closed = connection.closedAt, connection.flows.isEmpty, date.timeIntervalSince(closed) > closeGrace {
            connection = Connection(firstSeen: date)
        }
        connection.lastSeen = date
        connection.packetCount += 1
        if let app = connection.app {
            credit(app, bytes)
        } else {
            connection.unlinked = connection.unlinked.adding(bytes)
        }
        connections[key] = connection
    }

    public mutating func link(_ key: ConnectionKey, flow: FlowID, app: AppKey, at date: Date) {
        var connection = connections[key] ?? Connection(firstSeen: date)
        connection.app = app
        credit(app, connection.unlinked)
        connection.unlinked = .zero
        flows[flow] = FlowState(key: key, app: app)
        if let closed = closedBeforeLink.removeValue(forKey: flow) {
            flows[flow] = nil
            if connection.flows.isEmpty { connection.closedAt = closed }
        } else {
            connection.flows.insert(flow)
            connection.closedAt = nil
        }
        connections[key] = connection
    }

    /// Cumulative payload totals from a statistics report.
    public mutating func recordFlowTotals(flow: FlowID, bytesIn: Bytes, bytesOut: Bytes) {
        guard var state = flows[flow] else { return }
        let packetCount = connections[state.key]?.packetCount ?? 0
        let reported = UsageTotals(bytesIn: max(0, bytesIn), bytesOut: max(0, bytesOut))
        if !packetsActive && packetCount == state.packetCountAtReport {
            credit(
                state.app,
                UsageTotals(
                    bytesIn: max(0, reported.bytesIn - state.lastReported.bytesIn),
                    bytesOut: max(0, reported.bytesOut - state.lastReported.bytesOut)))
        }
        state.lastReported = reported
        state.packetCountAtReport = packetCount
        flows[flow] = state
    }

    public mutating func close(flow: FlowID, at date: Date) {
        guard let state = flows.removeValue(forKey: flow) else {
            closedBeforeLink[flow] = date
            return
        }
        guard var connection = connections[state.key] else { return }
        connection.flows.remove(flow)
        if connection.flows.isEmpty { connection.closedAt = date }
        connections[state.key] = connection
    }

    /// For a flow the filter can no longer see. Its connection keeps its app while busy and goes once it idles.
    public mutating func forget(flow: FlowID) {
        guard let state = flows.removeValue(forKey: flow) else { return }
        connections[state.key]?.flows.remove(flow)
    }

    /// For a filter that stops: its sockets can outlive it, but it never reports their closes.
    public mutating func forgetAllFlows() {
        for flow in Array(flows.keys) { forget(flow: flow) }
    }

    /// At a plan boundary even the packets still waiting for an app belong to the outgoing plan.
    public mutating func drain(at date: Date, includingUnlinked: Bool = false) -> [AppKey: UsageTotals] {
        for (key, var connection) in connections {
            if connection.app == nil, connection.unlinked != .zero,
                includingUnlinked || date.timeIntervalSince(connection.firstSeen) >= linkGrace
            {
                credit(.other, connection.unlinked)
                connection.unlinked = .zero
                connections[key] = connection
            }
            if isEvictable(connection, at: date) { connections[key] = nil }
        }
        closedBeforeLink = closedBeforeLink.filter { date.timeIntervalSince($0.value) <= closeGrace }
        let drained = pending.filter { $0.value != .zero }
        pending = [:]
        return drained
    }

    private func isEvictable(_ connection: Connection, at date: Date) -> Bool {
        guard connection.flows.isEmpty, connection.unlinked == .zero else { return false }
        if let closed = connection.closedAt { return date.timeIntervalSince(closed) > closeGrace }
        return date.timeIntervalSince(connection.lastSeen) > idleEviction
    }

    private mutating func credit(_ app: AppKey, _ bytes: UsageTotals) {
        guard bytes != .zero else { return }
        pending[app] = (pending[app] ?? .zero).adding(bytes)
    }

    private static func totals(_ packet: PacketInfo) -> UsageTotals {
        let length = Bytes(packet.ipLength)
        return packet.direction == .inbound
            ? UsageTotals(bytesIn: length, bytesOut: 0) : UsageTotals(bytesIn: 0, bytesOut: length)
    }
}

private struct Connection: Sendable {
    var app: AppKey?
    var firstSeen: Date
    var lastSeen: Date
    var closedAt: Date?
    var flows: Set<FlowID> = []
    var unlinked = UsageTotals.zero
    var packetCount = 0

    init(firstSeen: Date) {
        self.firstSeen = firstSeen
        self.lastSeen = firstSeen
    }
}

private struct FlowState: Sendable {
    let key: ConnectionKey
    let app: AppKey
    var lastReported = UsageTotals.zero
    var packetCountAtReport = 0
}

extension UsageTotals {
    fileprivate func adding(_ other: UsageTotals) -> UsageTotals {
        UsageTotals(bytesIn: bytesIn.saturatingAdd(other.bytesIn), bytesOut: bytesOut.saturatingAdd(other.bytesOut))
    }
}

/// Packet handlers can record traffic while the engine accounts for a previous batch.
public final class SharedMeter: Sendable {
    private let meter: Mutex<TrafficMeter>
    private let accounting = NSLock()

    public init(_ meter: TrafficMeter = TrafficMeter()) {
        self.meter = Mutex(meter)
    }

    public func withMeter<Result: Sendable>(_ body: (inout TrafficMeter) -> Result) -> Result {
        meter.withLock { body(&$0) }
    }

    /// Each batch reaches its plan before the next tick, pause or network change can drain another.
    public func withDrain<Result>(_ body: ([AppKey: UsageTotals], Date) -> Result) -> Result {
        accounting.withLock {
            let now = Date()
            let batch = withMeter { $0.drain(at: now) }
            return body(batch, now)
        }
    }
}
