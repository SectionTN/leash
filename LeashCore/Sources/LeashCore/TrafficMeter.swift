import Foundation
import Synchronization

public typealias FlowID = UUID

/// Joins packet counts to the apps that own their connections, in whatever order packets, links and closes arrive.
public struct TrafficMeter: Sendable {
    /// True while the packet provider runs. Statistics never count then, so relayed traffic isn't charged twice.
    public var packetsActive = false {
        didSet {
            if oldValue != packetsActive { statisticsGeneration &+= 1 }
        }
    }

    private var statisticsGeneration: UInt64 = 0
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
        guard packetsActive else { return }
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

    /// The server can send data before the first outbound byte reveals the local port.
    public mutating func opened(flow: FlowID, app: AppKey) {
        flows[flow] = FlowState(app: app, openingGeneration: statisticsGeneration)
    }

    public mutating func link(_ key: ConnectionKey, flow: FlowID, app: AppKey, at date: Date) {
        var connection = connections[key] ?? Connection(firstSeen: date)
        var state = flows[flow] ?? FlowState(app: app, openingGeneration: statisticsGeneration)
        // Packets after the last UDP flow closed could already belong to this flow.
        if key.proto == 17, state.key == nil {
            state.packetCountAtReport =
                connection.flows.isEmpty ? connection.packetCountAtClose : connection.packetCount
        }
        state.key = key
        flows[flow] = state
        connection.app = app
        credit(app, connection.unlinked)
        connection.unlinked = .zero
        if let closed = closedBeforeLink.removeValue(forKey: flow) {
            flows[flow] = nil
            if connection.flows.isEmpty { connection.closedAt = closed }
        } else {
            connection.flows.insert(flow)
            connection.closedAt = nil
        }
        connections[key] = connection
    }

    /// Cumulative totals can arrive out of order, including the final report.
    public mutating func recordFlowTotals(flow: FlowID, bytesIn: Bytes, bytesOut: Bytes) {
        guard var state = flows[flow], let key = state.key else { return }
        let packetCount = connections[key]?.packetCount ?? 0
        let previous = state.lastReported
        let reported = UsageTotals(bytesIn: max(previous.bytesIn, bytesIn), bytesOut: max(previous.bytesOut, bytesOut))
        guard reported != previous else { return }
        let baseline = state.reportGeneration ?? state.openingGeneration
        if !packetsActive, baseline == statisticsGeneration, packetCount == state.packetCountAtReport {
            credit(
                state.app,
                UsageTotals(
                    bytesIn: reported.bytesIn - previous.bytesIn, bytesOut: reported.bytesOut - previous.bytesOut))
        }
        state.lastReported = reported
        if bytesIn >= previous.bytesIn, bytesOut >= previous.bytesOut {
            state.packetCountAtReport = packetCount
            state.reportGeneration = statisticsGeneration
        }
        flows[flow] = state
    }

    public mutating func close(flow: FlowID, at date: Date, final: UsageTotals = .zero) {
        // A delayed close has no timestamp to separate bytes across a change of plan or counter.
        if !packetsActive, final != .zero, flows[flow]?.openingGeneration == statisticsGeneration {
            recordFlowTotals(flow: flow, bytesIn: final.bytesIn, bytesOut: final.bytesOut)
        }
        guard let key = flows.removeValue(forKey: flow)?.key else {
            closedBeforeLink[flow] = date
            return
        }
        guard var connection = connections[key] else { return }
        connection.flows.remove(flow)
        if connection.flows.isEmpty {
            connection.closedAt = date
            connection.packetCountAtClose = connection.packetCount
        }
        connections[key] = connection
    }

    /// For a flow the filter can no longer see. Its connection keeps its app while busy and goes once it idles.
    public mutating func forget(flow: FlowID) {
        guard let key = flows.removeValue(forKey: flow)?.key else { return }
        connections[key]?.flows.remove(flow)
    }

    /// For a filter that stops: its sockets can outlive it, but it never reports their closes.
    public mutating func forgetAllFlows() {
        for flow in Array(flows.keys) { forget(flow: flow) }
    }

    /// At a plan boundary even the packets still waiting for an app belong to the outgoing plan.
    public mutating func drain(at date: Date, includingUnlinked: Bool = false) -> [AppKey: UsageTotals] {
        // The next cumulative report can span two plans or a full pause.
        if includingUnlinked { statisticsGeneration &+= 1 }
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
    var packetCountAtClose = 0

    init(firstSeen: Date) {
        self.firstSeen = firstSeen
        self.lastSeen = firstSeen
    }
}

private struct FlowState: Sendable {
    var key: ConnectionKey?
    let app: AppKey
    let openingGeneration: UInt64
    var reportGeneration: UInt64?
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
