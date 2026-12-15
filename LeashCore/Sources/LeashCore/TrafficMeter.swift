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
    private var lastPlanChange: UInt64 = 0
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
        connection.packetBytes = connection.packetBytes.adding(bytes)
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
        // A reused socket can receive packets before its new flow is linked.
        if state.key == nil {
            state.packetBytesAtReport =
                connection.flows.isEmpty ? connection.matchedPacketBytes : connection.packetBytes
            state.matchedPacketBytes = state.packetBytesAtReport
        }
        state.key = key
        flows[flow] = state
        connection.app = app
        credit(app, connection.unlinked)
        connection.unlinked = .zero
        if let closed = closedBeforeLink.removeValue(forKey: flow) {
            flows[flow] = nil
            connection.unlink(flow, closedAt: closed)
        } else {
            connection.flows.insert(flow)
            connection.closedAt = nil
        }
        connections[key] = connection
    }

    /// Cumulative totals can arrive out of order, including the final report.
    public mutating func recordFlowTotals(flow: FlowID, bytesIn: Bytes, bytesOut: Bytes) {
        record(UsageTotals(bytesIn: bytesIn, bytesOut: bytesOut), for: flow, final: false)
    }

    private mutating func record(_ totals: UsageTotals, for flow: FlowID, final: Bool) {
        guard var state = flows[flow], let key = state.key, var connection = connections[key] else { return }
        let previous = state.lastReported
        let reported = UsageTotals(
            bytesIn: max(previous.bytesIn, totals.bytesIn), bytesOut: max(previous.bytesOut, totals.bytesOut))
        guard reported != previous else { return }
        let packets = connection.packetBytes
        let baseline = state.reportGeneration ?? state.openingGeneration
        // A report from before a plan change or pause cannot claim the new plan's packets.
        if baseline < lastPlanChange {
            guard !final else { return }
            if state.firstReportAfterChange != lastPlanChange || reported != totals {
                state.lastReported = reported
                if reported == totals { state.firstReportAfterChange = lastPlanChange }
                flows[flow] = state
                return
            }
        }
        let delta = reported.subtracting(previous)
        // UDP flows on one port share the same packets. Deduct each byte from at most one report.
        let overlap = delta.limited(to: packets.subtracting(connection.matchedPacketBytes))
            .limited(to: packets.subtracting(state.matchedPacketBytes))
        if overlap != .zero {
            connection.matchedPacketBytes = connection.matchedPacketBytes.adding(overlap)
            state.matchedPacketBytes = state.matchedPacketBytes.adding(overlap)
            connections[key] = connection
        }
        // A close can match shared packets, but cannot date its remaining bytes across a change.
        if final, state.openingGeneration != statisticsGeneration { return }
        if !packetsActive, baseline == statisticsGeneration, packets == state.packetBytesAtReport {
            credit(state.app, delta.subtracting(overlap))
        }
        guard !final else { return }
        state.packetBytesAtReport = packets
        state.lastReported = reported
        if reported == totals { state.reportGeneration = statisticsGeneration }
        flows[flow] = state
    }

    public mutating func close(flow: FlowID, at date: Date, final: UsageTotals = .zero) {
        if final != .zero { record(final, for: flow, final: true) }
        guard let key = flows.removeValue(forKey: flow)?.key else {
            closedBeforeLink[flow] = date
            return
        }
        connections[key]?.unlink(flow, closedAt: date)
    }

    /// For a flow the filter can no longer see. Its connection keeps its app while busy and goes once it idles.
    public mutating func forget(flow: FlowID) {
        guard let key = flows.removeValue(forKey: flow)?.key else { return }
        connections[key]?.unlink(flow, closedAt: nil)
    }

    /// For a filter that stops: its sockets can outlive it, but it never reports their closes.
    public mutating func forgetAllFlows() {
        for flow in Array(flows.keys) { forget(flow: flow) }
    }

    /// At a plan boundary even the packets still waiting for an app belong to the outgoing plan.
    public mutating func drain(at date: Date, includingUnlinked: Bool = false) -> [AppKey: UsageTotals] {
        // The next cumulative report can span two plans or a full pause.
        if includingUnlinked {
            statisticsGeneration &+= 1
            lastPlanChange = statisticsGeneration
        }
        for (key, var connection) in connections {
            if includingUnlinked {
                connection.matchedPacketBytes = connection.packetBytes
                connections[key] = connection
            }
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
    var packetBytes = UsageTotals.zero
    var matchedPacketBytes = UsageTotals.zero

    init(firstSeen: Date) {
        self.firstSeen = firstSeen
        self.lastSeen = firstSeen
    }

    mutating func unlink(_ flow: FlowID, closedAt date: Date?) {
        flows.remove(flow)
        guard flows.isEmpty else { return }
        closedAt = date
        matchedPacketBytes = packetBytes
    }
}

private struct FlowState: Sendable {
    var key: ConnectionKey?
    let app: AppKey
    let openingGeneration: UInt64
    var firstReportAfterChange: UInt64?
    var reportGeneration: UInt64?
    var lastReported = UsageTotals.zero
    var matchedPacketBytes = UsageTotals.zero
    var packetBytesAtReport = UsageTotals.zero
}

extension UsageTotals {
    fileprivate func limited(to limit: UsageTotals) -> UsageTotals {
        UsageTotals(bytesIn: min(bytesIn, limit.bytesIn), bytesOut: min(bytesOut, limit.bytesOut))
    }

    fileprivate func subtracting(_ previous: UsageTotals) -> UsageTotals {
        UsageTotals(bytesIn: max(0, bytesIn - previous.bytesIn), bytesOut: max(0, bytesOut - previous.bytesOut))
    }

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
