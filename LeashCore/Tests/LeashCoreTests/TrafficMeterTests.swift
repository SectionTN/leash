import Foundation
import Testing

@testable import LeashCore

struct TrafficMeterTests {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    let claude = AppKey.identifier("com.anthropic.claude-code")
    let dia = AppKey.signed(team: "DIA", identifier: "company.thebrowser.dia")
    let remote = IPAddressBits(bytes: [160, 79, 104, 10])!
    let local = IPAddressBits(bytes: [10, 99, 66, 67])!
    let flowA = UUID()
    let flowB = UUID()

    var key: ConnectionKey { .tcp(localPort: 49530, remote: remote, remotePort: 443) }

    func tcp(in bytesIn: Int = 0, out bytesOut: Int = 0) -> PacketInfo {
        PacketInfo(
            proto: 6, local: local, localPort: 49530, remote: remote, remotePort: 443,
            ipLength: bytesIn > 0 ? bytesIn : bytesOut, direction: bytesIn > 0 ? .inbound : .outbound)
    }

    func udp(port: UInt16, in bytesIn: Int) -> PacketInfo {
        PacketInfo(
            proto: 17, local: local, localPort: port, remote: remote, remotePort: 443, ipLength: bytesIn,
            direction: .inbound)
    }

    func icmp(_ bytes: Int) -> PacketInfo {
        PacketInfo(
            proto: 1, local: local, localPort: 0, remote: remote, remotePort: 0, ipLength: bytes, direction: .inbound)
    }

    @Test func aDrainFinishesAccountingBeforeTheNextDrainWhilePacketsStillArrive() {
        let shared = SharedMeter()
        let packet = icmp(100)
        shared.withMeter { $0.record(packet, at: Date()) }
        DispatchQueue.concurrentPerform(iterations: 100) { _ in
            shared.withDrain { drained, now in
                #expect(drained[.other]?.total == 100)
                shared.withMeter { $0.record(packet, at: now) }
            }
        }
    }

    @Test func packetsBeforeTheLinkGoToTheApp() {
        var meter = TrafficMeter()
        meter.record(tcp(out: 60), at: t0)
        meter.link(key, flow: flowA, app: claude, at: t0 + 0.01)
        meter.record(tcp(in: 1500), at: t0 + 0.02)
        #expect(meter.drain(at: t0 + 1) == [claude: UsageTotals(bytesIn: 1500, bytesOut: 60)])
        #expect(meter.drain(at: t0 + 2) == [:])
    }

    @Test func unlinkedBytesGoToOtherAfterTheGrace() {
        var meter = TrafficMeter()
        meter.record(tcp(in: 700), at: t0)
        #expect(meter.drain(at: t0 + 1) == [:])
        #expect(meter.drain(at: t0 + 6) == [.other: UsageTotals(bytesIn: 700, bytesOut: 0)])
        meter.record(tcp(in: 50), at: t0 + 7)
        #expect(meter.drain(at: t0 + 8) == [.other: UsageTotals(bytesIn: 50, bytesOut: 0)])
    }

    @Test func aLateLinkCannotMoveEarlierTrafficToAnotherPlan() {
        var meter = TrafficMeter()
        meter.record(tcp(in: 700), at: t0)
        let previous = meter.drain(at: t0 + 1, includingUnlinked: true)
        meter.link(key, flow: flowA, app: dia, at: t0 + 2)
        meter.record(tcp(in: 50), at: t0 + 3)
        #expect(previous == [.other: UsageTotals(bytesIn: 700, bytesOut: 0)])
        #expect(meter.drain(at: t0 + 4) == [dia: UsageTotals(bytesIn: 50, bytesOut: 0)])
    }

    @Test func icmpGoesStraightToOther() {
        var meter = TrafficMeter()
        meter.record(icmp(84), at: t0)
        #expect(meter.drain(at: t0) == [.other: UsageTotals(bytesIn: 84, bytesOut: 0)])
    }

    @Test func linkAfterCloseInsideTheGraceStillAttributes() {
        var meter = TrafficMeter()
        meter.record(tcp(out: 300), at: t0)
        meter.record(tcp(in: 900), at: t0 + 0.1)
        meter.close(flow: flowA, at: t0 + 0.2)
        meter.link(key, flow: flowA, app: claude, at: t0 + 0.3)
        #expect(meter.drain(at: t0 + 1) == [claude: UsageTotals(bytesIn: 900, bytesOut: 300)])
        meter.record(tcp(in: 40), at: t0 + 3)
        #expect(meter.drain(at: t0 + 4) == [claude: UsageTotals(bytesIn: 40, bytesOut: 0)])
    }

    @Test func trailingPacketsAfterCloseStillCountForTheApp() {
        var meter = TrafficMeter()
        meter.link(key, flow: flowA, app: claude, at: t0)
        meter.close(flow: flowA, at: t0 + 1)
        meter.record(tcp(in: 52), at: t0 + 2)
        #expect(meter.drain(at: t0 + 3) == [claude: UsageTotals(bytesIn: 52, bytesOut: 0)])
    }

    @Test func aReusedKeyAfterTheCloseGraceIsANewConnection() {
        var meter = TrafficMeter()
        meter.link(key, flow: flowA, app: claude, at: t0)
        meter.close(flow: flowA, at: t0 + 1)
        meter.record(tcp(in: 100), at: t0 + 20)
        #expect(meter.drain(at: t0 + 21) == [:])
        #expect(meter.drain(at: t0 + 26) == [.other: UsageTotals(bytesIn: 100, bytesOut: 0)])
    }

    @Test func aForgottenFlowsConnectionKeepsItsAppWhileBusy() {
        var meter = TrafficMeter()
        meter.link(key, flow: flowA, app: claude, at: t0)
        meter.forgetAllFlows()
        meter.recordFlowTotals(flow: flowA, bytesIn: 500, bytesOut: 0)
        meter.record(tcp(in: 100), at: t0 + 20)
        #expect(meter.drain(at: t0 + 21) == [claude: UsageTotals(bytesIn: 100, bytesOut: 0)])
    }

    @Test func aForgottenFlowsConnectionIsEvictedOnceIdle() {
        var meter = TrafficMeter()
        meter.link(key, flow: flowA, app: claude, at: t0)
        meter.forgetAllFlows()
        #expect(meter.drain(at: t0 + 200) == [:])
        meter.record(tcp(in: 100), at: t0 + 201)
        #expect(meter.drain(at: t0 + 202) == [:])
        #expect(meter.drain(at: t0 + 207) == [.other: UsageTotals(bytesIn: 100, bytesOut: 0)])
    }

    @Test func udpTwoFlowsOfOneAppOnOnePort() {
        var meter = TrafficMeter()
        meter.link(.udp(localPort: 5353), flow: flowA, app: dia, at: t0)
        meter.link(.udp(localPort: 5353), flow: flowB, app: dia, at: t0)
        meter.record(udp(port: 5353, in: 100), at: t0 + 1)
        meter.close(flow: flowA, at: t0 + 2)
        meter.record(udp(port: 5353, in: 200), at: t0 + 20)
        #expect(meter.drain(at: t0 + 21) == [dia: UsageTotals(bytesIn: 300, bytesOut: 0)])
    }

    @Test func udpPortReusedByAnotherApp() {
        var meter = TrafficMeter()
        meter.link(.udp(localPort: 53696), flow: flowA, app: dia, at: t0)
        meter.record(udp(port: 53696, in: 100), at: t0 + 1)
        meter.link(.udp(localPort: 53696), flow: flowB, app: claude, at: t0 + 2)
        meter.record(udp(port: 53696, in: 200), at: t0 + 3)
        #expect(
            meter.drain(at: t0 + 4) == [
                dia: UsageTotals(bytesIn: 100, bytesOut: 0), claude: UsageTotals(bytesIn: 200, bytesOut: 0),
            ])
    }

    @Test func statisticsNeverCountWhilePacketsAreActive() {
        var meter = TrafficMeter()
        meter.packetsActive = true
        meter.link(key, flow: flowA, app: claude, at: t0)
        meter.recordFlowTotals(flow: flowA, bytesIn: 5_000, bytesOut: 300)
        #expect(meter.drain(at: t0 + 1)[claude] == nil)
    }

    @Test func statisticsCountOnlyWithoutPackets() {
        var meter = TrafficMeter()
        meter.packetsActive = false
        meter.link(key, flow: flowA, app: claude, at: t0)
        meter.recordFlowTotals(flow: flowA, bytesIn: 1_000, bytesOut: 100)
        meter.recordFlowTotals(flow: flowA, bytesIn: 5_000, bytesOut: 300)
        #expect(meter.drain(at: t0 + 1)[claude] == UsageTotals(bytesIn: 5_000, bytesOut: 300))
    }

    @Test func statisticsForAnUnknownFlowAreIgnored() {
        var meter = TrafficMeter()
        meter.recordFlowTotals(flow: flowA, bytesIn: 5_000, bytesOut: 300)
        #expect(meter.drain(at: t0 + 1) == [:])
    }

    @Test func switchingFromPacketsToStatisticsNeverCountsTwice() {
        var meter = TrafficMeter()
        meter.packetsActive = true
        meter.link(key, flow: flowA, app: claude, at: t0)
        meter.record(tcp(in: 4_000), at: t0 + 1)
        meter.packetsActive = false
        meter.recordFlowTotals(flow: flowA, bytesIn: 4_100, bytesOut: 0)
        meter.recordFlowTotals(flow: flowA, bytesIn: 9_100, bytesOut: 0)
        #expect(meter.drain(at: t0 + 3)[claude] == UsageTotals(bytesIn: 9_000, bytesOut: 0))
    }

    @Test func switchingFromStatisticsToPacketsNeverCountsTwice() {
        var meter = TrafficMeter()
        meter.packetsActive = false
        meter.link(key, flow: flowA, app: claude, at: t0)
        meter.recordFlowTotals(flow: flowA, bytesIn: 1_000, bytesOut: 0)
        meter.packetsActive = true
        meter.record(tcp(in: 500), at: t0 + 1)
        meter.recordFlowTotals(flow: flowA, bytesIn: 1_700, bytesOut: 0)
        #expect(meter.drain(at: t0 + 2)[claude] == UsageTotals(bytesIn: 1_500, bytesOut: 0))
    }

    @Test func packetsBeforeTheLinkBlockTheFirstStatisticsReport() {
        var meter = TrafficMeter()
        meter.packetsActive = true
        meter.record(tcp(in: 2_000), at: t0)
        meter.link(key, flow: flowA, app: claude, at: t0 + 0.1)
        meter.packetsActive = false
        meter.recordFlowTotals(flow: flowA, bytesIn: 2_000, bytesOut: 0)
        #expect(meter.drain(at: t0 + 1)[claude] == UsageTotals(bytesIn: 2_000, bytesOut: 0))
    }

    @Test func concurrentRecordsSumExactly() async {
        let shared = SharedMeter()
        let (key, flow, app, start, packet) = (key, flowA, claude, t0, tcp(in: 100))
        shared.withMeter { $0.link(key, flow: flow, app: app, at: start) }
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<8 {
                group.addTask {
                    for _ in 0..<10_000 { shared.withMeter { $0.record(packet, at: start) } }
                }
            }
        }
        #expect(shared.withMeter { $0.drain(at: start + 1) }[app]?.bytesIn == 8_000_000)
    }
}

struct TrafficMeterHostileInputTests {
    @Test func negativeStatisticsTotalsAreIgnored() {
        var meter = TrafficMeter()
        let flow = UUID()
        let app = AppKey.identifier("com.example.app")
        meter.link(.udp(localPort: 5000), flow: flow, app: app, at: Date())
        meter.recordFlowTotals(flow: flow, bytesIn: .min, bytesOut: -5)
        meter.recordFlowTotals(flow: flow, bytesIn: 100, bytesOut: 10)
        #expect(meter.drain(at: Date())[app] == UsageTotals(bytesIn: 100, bytesOut: 10))
    }
}
