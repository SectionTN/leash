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

    private func packetMeter() -> TrafficMeter {
        var meter = TrafficMeter()
        meter.packetsActive = true
        return meter
    }

    @Test func aDrainFinishesAccountingBeforeTheNextDrainWhilePacketsStillArrive() {
        let shared = SharedMeter(packetMeter())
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
        var meter = packetMeter()
        meter.record(tcp(out: 60), at: t0)
        meter.link(key, flow: flowA, app: claude, at: t0 + 0.01)
        meter.record(tcp(in: 1500), at: t0 + 0.02)
        #expect(meter.drain(at: t0 + 1) == [claude: UsageTotals(bytesIn: 1500, bytesOut: 60)])
        #expect(meter.drain(at: t0 + 2) == [:])
    }

    @Test func unlinkedBytesGoToOtherAfterTheGrace() {
        var meter = packetMeter()
        meter.record(tcp(in: 700), at: t0)
        #expect(meter.drain(at: t0 + 1) == [:])
        #expect(meter.drain(at: t0 + 6) == [.other: UsageTotals(bytesIn: 700, bytesOut: 0)])
        meter.record(tcp(in: 50), at: t0 + 7)
        #expect(meter.drain(at: t0 + 8) == [.other: UsageTotals(bytesIn: 50, bytesOut: 0)])
    }

    @Test func aLateLinkCannotMoveEarlierTrafficToAnotherPlan() {
        var meter = packetMeter()
        meter.record(tcp(in: 700), at: t0)
        let previous = meter.drain(at: t0 + 1, includingUnlinked: true)
        meter.link(key, flow: flowA, app: dia, at: t0 + 2)
        meter.record(tcp(in: 50), at: t0 + 3)
        #expect(previous == [.other: UsageTotals(bytesIn: 700, bytesOut: 0)])
        #expect(meter.drain(at: t0 + 4) == [dia: UsageTotals(bytesIn: 50, bytesOut: 0)])
    }

    @Test func icmpGoesStraightToOther() {
        var meter = packetMeter()
        meter.record(icmp(84), at: t0)
        #expect(meter.drain(at: t0) == [.other: UsageTotals(bytesIn: 84, bytesOut: 0)])
    }

    @Test func linkAfterCloseInsideTheGraceStillAttributes() {
        var meter = packetMeter()
        meter.record(tcp(out: 300), at: t0)
        meter.record(tcp(in: 900), at: t0 + 0.1)
        meter.close(flow: flowA, at: t0 + 0.2)
        meter.link(key, flow: flowA, app: claude, at: t0 + 0.3)
        #expect(meter.drain(at: t0 + 1) == [claude: UsageTotals(bytesIn: 900, bytesOut: 300)])
        meter.record(tcp(in: 40), at: t0 + 3)
        #expect(meter.drain(at: t0 + 4) == [claude: UsageTotals(bytesIn: 40, bytesOut: 0)])
    }

    @Test func trailingPacketsAfterCloseStillCountForTheApp() {
        var meter = packetMeter()
        meter.link(key, flow: flowA, app: claude, at: t0)
        meter.close(flow: flowA, at: t0 + 1)
        meter.record(tcp(in: 52), at: t0 + 2)
        #expect(meter.drain(at: t0 + 3) == [claude: UsageTotals(bytesIn: 52, bytesOut: 0)])
    }

    @Test func aReusedKeyAfterTheCloseGraceIsANewConnection() {
        var meter = packetMeter()
        meter.link(key, flow: flowA, app: claude, at: t0)
        meter.close(flow: flowA, at: t0 + 1)
        meter.record(tcp(in: 100), at: t0 + 20)
        #expect(meter.drain(at: t0 + 21) == [:])
        #expect(meter.drain(at: t0 + 26) == [.other: UsageTotals(bytesIn: 100, bytesOut: 0)])
    }

    @Test func aForgottenFlowsConnectionKeepsItsAppWhileBusy() {
        var meter = packetMeter()
        meter.link(key, flow: flowA, app: claude, at: t0)
        meter.forgetAllFlows()
        meter.recordFlowTotals(flow: flowA, bytesIn: 500, bytesOut: 0)
        meter.record(tcp(in: 100), at: t0 + 20)
        #expect(meter.drain(at: t0 + 21) == [claude: UsageTotals(bytesIn: 100, bytesOut: 0)])
    }

    @Test func aForgottenFlowsConnectionIsEvictedOnceIdle() {
        var meter = packetMeter()
        meter.link(key, flow: flowA, app: claude, at: t0)
        meter.forgetAllFlows()
        #expect(meter.drain(at: t0 + 200) == [:])
        meter.record(tcp(in: 100), at: t0 + 201)
        #expect(meter.drain(at: t0 + 202) == [:])
        #expect(meter.drain(at: t0 + 207) == [.other: UsageTotals(bytesIn: 100, bytesOut: 0)])
    }

    @Test func udpTwoFlowsOfOneAppOnOnePort() {
        var meter = packetMeter()
        meter.link(.udp(localPort: 5353), flow: flowA, app: dia, at: t0)
        meter.link(.udp(localPort: 5353), flow: flowB, app: dia, at: t0)
        meter.record(udp(port: 5353, in: 100), at: t0 + 1)
        meter.close(flow: flowA, at: t0 + 2)
        meter.record(udp(port: 5353, in: 200), at: t0 + 20)
        #expect(meter.drain(at: t0 + 21) == [dia: UsageTotals(bytesIn: 300, bytesOut: 0)])
    }

    @Test func udpPortReusedByAnotherApp() {
        var meter = packetMeter()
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

    @Test func olderStatisticsCannotCountTheSameBytesAgain() {
        var meter = TrafficMeter()
        meter.link(key, flow: flowA, app: claude, at: t0)
        meter.recordFlowTotals(flow: flowA, bytesIn: 5_000, bytesOut: 200)
        meter.recordFlowTotals(flow: flowA, bytesIn: 2_000, bytesOut: 300)
        meter.recordFlowTotals(flow: flowA, bytesIn: 5_000, bytesOut: 100)
        meter.recordFlowTotals(flow: flowA, bytesIn: 5_100, bytesOut: 310)
        #expect(meter.drain(at: t0 + 1)[claude] == UsageTotals(bytesIn: 5_100, bytesOut: 310))
    }

    @Test func aShortFlowCanReportItsOnlyBytesAtClose() {
        var meter = TrafficMeter()
        let final = UsageTotals(bytesIn: 65_536, bytesOut: 480)
        meter.opened(flow: flowA, app: claude)
        meter.link(key, flow: flowA, app: claude, at: t0)
        meter.close(flow: flowA, at: t0 + 0.1, final: final)
        meter.close(flow: flowA, at: t0 + 0.2, final: final)
        meter.recordFlowTotals(flow: flowA, bytesIn: 90_000, bytesOut: 550)
        #expect(meter.drain(at: t0 + 1) == [claude: final])
    }

    @Test func aLateLinkCannotMoveAClosedFlowsBytesToAnotherPlan() {
        var meter = TrafficMeter()
        meter.opened(flow: flowA, app: claude)
        _ = meter.drain(at: t0 + 1, includingUnlinked: true)
        meter.link(key, flow: flowA, app: claude, at: t0 + 2)
        meter.close(flow: flowA, at: t0 + 3, final: UsageTotals(bytesIn: 4_000, bytesOut: 20))
        #expect(meter.drain(at: t0 + 4).isEmpty)
    }

    @Test func aCloseBeforeBindingCannotLeaveAFlowCountingLaterReports() {
        var meter = TrafficMeter()
        meter.opened(flow: flowA, app: claude)
        meter.close(flow: flowA, at: t0 + 1, final: UsageTotals(bytesIn: 900, bytesOut: 70))
        meter.link(key, flow: flowA, app: claude, at: t0 + 2)
        meter.recordFlowTotals(flow: flowA, bytesIn: 1_000, bytesOut: 100)
        #expect(meter.drain(at: t0 + 3).isEmpty)
    }

    @Test func aCloseAddsOnlyTheRemainingBytesInEachDirection() {
        var meter = TrafficMeter()
        meter.link(key, flow: flowA, app: claude, at: t0)
        meter.recordFlowTotals(flow: flowA, bytesIn: 5_000, bytesOut: 500)
        #expect(meter.drain(at: t0 + 1)[claude] == UsageTotals(bytesIn: 5_000, bytesOut: 500))
        meter.close(flow: flowA, at: t0 + 2, final: UsageTotals(bytesIn: 4_900, bytesOut: 600))
        #expect(meter.drain(at: t0 + 3)[claude] == UsageTotals(bytesIn: 0, bytesOut: 100))
    }

    @Test func aCloseCannotReplacePacketCountsOrCountAnUnknownFlow() {
        var meter = TrafficMeter()
        let final = UsageTotals(bytesIn: 2_000, bytesOut: 100)
        meter.packetsActive = true
        meter.link(key, flow: flowA, app: claude, at: t0)
        meter.close(flow: flowA, at: t0 + 1, final: final)
        meter.record(tcp(in: 300), at: t0 + 1.1)
        meter.packetsActive = false
        meter.close(flow: flowB, at: t0 + 2, final: final)
        meter.link(key, flow: flowB, app: dia, at: t0 + 2.1)
        #expect(meter.drain(at: t0 + 3) == [claude: UsageTotals(bytesIn: 300, bytesOut: 0)])
    }

    @Test func switchingCountersRequiresANewBaselineEvenWithoutLinkedPackets() {
        var meter = TrafficMeter()
        meter.link(key, flow: flowA, app: claude, at: t0)
        meter.packetsActive = true
        meter.packetsActive = false
        meter.close(flow: flowA, at: t0 + 1, final: UsageTotals(bytesIn: 3_000, bytesOut: 100))
        #expect(meter.drain(at: t0 + 2).isEmpty)
    }

    @Test(arguments: [100, 400] as [Bytes])
    func aDelayedReportCannotMakeTheCloseCountPacketsAgain(reported: Bytes) {
        var meter = TrafficMeter()
        meter.link(key, flow: flowA, app: claude, at: t0)
        meter.recordFlowTotals(flow: flowA, bytesIn: 100, bytesOut: 0)
        #expect(meter.drain(at: t0 + 1)[claude]?.bytesIn == 100)
        meter.packetsActive = true
        meter.record(tcp(in: 800), at: t0 + 2)
        meter.packetsActive = false
        meter.recordFlowTotals(flow: flowA, bytesIn: reported, bytesOut: 0)
        meter.close(flow: flowA, at: t0 + 3, final: UsageTotals(bytesIn: 900, bytesOut: 0))
        #expect(meter.drain(at: t0 + 4)[claude]?.bytesIn == 800)
    }

    @Test func aCloseCountsTheRemainingBytesOnceStatisticsResume() {
        var meter = packetMeter()
        meter.link(key, flow: flowA, app: dia, at: t0)
        meter.record(tcp(in: 4_000), at: t0 + 1)
        meter.packetsActive = false
        meter.recordFlowTotals(flow: flowA, bytesIn: 4_100, bytesOut: 0)
        meter.recordFlowTotals(flow: flowA, bytesIn: 9_100, bytesOut: 0)
        #expect(meter.drain(at: t0 + 2)[dia]?.total == 9_000)
        meter.close(flow: flowA, at: t0 + 3, final: UsageTotals(bytesIn: 9_350, bytesOut: 25))
        #expect(meter.drain(at: t0 + 4)[dia] == UsageTotals(bytesIn: 250, bytesOut: 25))
    }

    @Test(arguments: [false, true])
    func aCloseAfterAPlanChangeNeedsANewBaseline(established: Bool) {
        var meter = TrafficMeter()
        meter.link(key, flow: flowA, app: dia, at: t0)
        meter.recordFlowTotals(flow: flowA, bytesIn: 100, bytesOut: 20)
        #expect(meter.drain(at: t0 + 1, includingUnlinked: true)[dia]?.total == 120)
        meter.recordFlowTotals(flow: flowA, bytesIn: 400, bytesOut: 50)
        if established { meter.recordFlowTotals(flow: flowA, bytesIn: 900, bytesOut: 100) }
        meter.close(flow: flowA, at: t0 + 2, final: UsageTotals(bytesIn: 1_050, bytesOut: 140))
        let expected: [AppKey: UsageTotals] = established ? [dia: UsageTotals(bytesIn: 150, bytesOut: 40)] : [:]
        #expect(meter.drain(at: t0 + 3) == expected)
    }

    @Test func aCloseDeductsPacketsLeftUnmatchedByADelayedReport() {
        var meter = TrafficMeter()
        meter.link(key, flow: flowA, app: dia, at: t0)
        meter.recordFlowTotals(flow: flowA, bytesIn: 100, bytesOut: 0)
        meter.packetsActive = true
        meter.record(tcp(in: 800), at: t0 + 1)
        meter.packetsActive = false
        meter.recordFlowTotals(flow: flowA, bytesIn: 400, bytesOut: 0)
        #expect(meter.drain(at: t0 + 2)[dia]?.total == 900)
        meter.close(flow: flowA, at: t0 + 3, final: UsageTotals(bytesIn: 1_100, bytesOut: 60))
        #expect(meter.drain(at: t0 + 4)[dia] == UsageTotals(bytesIn: 200, bytesOut: 60))
    }

    @Test func aDelayedReportCannotCountPacketsAgainOnTheNextUpdate() {
        var meter = TrafficMeter()
        meter.link(key, flow: flowA, app: dia, at: t0)
        meter.recordFlowTotals(flow: flowA, bytesIn: 100, bytesOut: 0)
        meter.packetsActive = true
        meter.record(tcp(in: 800), at: t0 + 1)
        meter.packetsActive = false
        meter.recordFlowTotals(flow: flowA, bytesIn: 400, bytesOut: 0)
        meter.recordFlowTotals(flow: flowA, bytesIn: 900, bytesOut: 0)
        #expect(meter.drain(at: t0 + 2)[dia] == UsageTotals(bytesIn: 900, bytesOut: 0))
        meter.recordFlowTotals(flow: flowA, bytesIn: 1_100, bytesOut: 60)
        #expect(meter.drain(at: t0 + 3)[dia] == UsageTotals(bytesIn: 200, bytesOut: 60))
    }

    @Test func downloadsCanResumeWhileUploadsStillOverlapPackets() {
        var meter = TrafficMeter()
        meter.link(key, flow: flowA, app: dia, at: t0)
        meter.packetsActive = true
        meter.record(tcp(in: 500), at: t0 + 1)
        meter.record(tcp(out: 300), at: t0 + 1)
        meter.packetsActive = false
        meter.recordFlowTotals(flow: flowA, bytesIn: 510, bytesOut: 50)
        #expect(meter.drain(at: t0 + 2)[dia] == UsageTotals(bytesIn: 500, bytesOut: 300))
        meter.recordFlowTotals(flow: flowA, bytesIn: 710, bytesOut: 100)
        meter.recordFlowTotals(flow: flowA, bytesIn: 740, bytesOut: 330)
        #expect(meter.drain(at: t0 + 3)[dia] == UsageTotals(bytesIn: 230, bytesOut: 30))
    }

    @Test(arguments: [false, true])
    func aReusedTCPSocketDoesNotInheritPacketsFromAnEarlierFlow(stopped: Bool) {
        var meter = packetMeter()
        meter.link(key, flow: flowA, app: dia, at: t0)
        meter.record(tcp(in: 4_000), at: t0 + 1)
        if stopped {
            meter.forgetAllFlows()
        } else {
            meter.close(flow: flowA, at: t0 + 2)
        }
        meter.packetsActive = false
        meter.link(key, flow: flowB, app: dia, at: t0 + 3)
        meter.recordFlowTotals(flow: flowB, bytesIn: 100, bytesOut: 0)
        meter.recordFlowTotals(flow: flowB, bytesIn: 600, bytesOut: 0)
        #expect(meter.drain(at: t0 + 4)[dia]?.total == 4_600)
    }

    @Test func twoFlowsSharingAUDPPortDeductEachPacketOnlyOnce() {
        var meter = packetMeter()
        let port = ConnectionKey.udp(localPort: 5353)
        meter.link(port, flow: flowA, app: dia, at: t0)
        meter.link(port, flow: flowB, app: dia, at: t0)
        meter.record(udp(port: 5353, in: 400), at: t0 + 1)
        meter.record(udp(port: 5353, in: 400), at: t0 + 2)
        meter.packetsActive = false
        for flow in [flowA, flowB] {
            meter.recordFlowTotals(flow: flow, bytesIn: 400, bytesOut: 0)
        }
        for flow in [flowB, flowA] {
            meter.recordFlowTotals(flow: flow, bytesIn: 600, bytesOut: 0)
        }
        #expect(meter.drain(at: t0 + 3)[dia]?.total == 1_200)
    }

    @Test(arguments: [false, true])
    func aClosingUDPFlowAccountsForItsOwnPacketsDuringACounterSwitch(closeFirst: Bool) {
        var meter = packetMeter()
        let port = ConnectionKey.udp(localPort: 5353)
        meter.link(port, flow: flowA, app: dia, at: t0)
        meter.link(port, flow: flowB, app: dia, at: t0)
        meter.record(udp(port: 5353, in: 400), at: t0 + 1)
        meter.record(udp(port: 5353, in: 400), at: t0 + 2)
        if !closeFirst { meter.packetsActive = false }
        meter.close(flow: flowA, at: t0 + 3, final: UsageTotals(bytesIn: 400, bytesOut: 100))
        meter.packetsActive = false
        meter.recordFlowTotals(flow: flowB, bytesIn: 400, bytesOut: 0)
        meter.recordFlowTotals(flow: flowB, bytesIn: 600, bytesOut: 0)
        #expect(meter.drain(at: t0 + 4)[dia] == UsageTotals(bytesIn: 1_000, bytesOut: 0))
    }

    @Test(arguments: [false, true], [false, true])
    func aSharedUDPCloseCountsTheSameInEitherReportOrder(siblingFirst: Bool, finalOnly: Bool) {
        var meter = packetMeter()
        let port = ConnectionKey.udp(localPort: 5353)
        meter.link(port, flow: flowA, app: dia, at: t0)
        meter.link(port, flow: flowB, app: dia, at: t0)
        meter.record(udp(port: 5353, in: 400), at: t0 + 1)
        meter.record(udp(port: 5353, in: 400), at: t0 + 2)
        meter.packetsActive = false
        meter.recordFlowTotals(flow: flowA, bytesIn: 400, bytesOut: 0)
        func finishSibling(_ meter: inout TrafficMeter, at date: Date) {
            if !finalOnly { meter.recordFlowTotals(flow: flowB, bytesIn: 400, bytesOut: 0) }
            meter.close(flow: flowB, at: date, final: UsageTotals(bytesIn: 400, bytesOut: 0))
        }
        if siblingFirst { finishSibling(&meter, at: t0 + 3) }
        meter.close(flow: flowA, at: t0 + 4, final: UsageTotals(bytesIn: 600, bytesOut: 25))
        if !siblingFirst { finishSibling(&meter, at: t0 + 5) }
        #expect(meter.drain(at: t0 + 6) == [dia: UsageTotals(bytesIn: 1_000, bytesOut: 25)])
    }

    enum PortUse: CaseIterable { case shared, closed, reused, closedAgain }

    @Test(arguments: [false, true], PortUse.allCases)
    func sharedUDPPacketsBeforeTheLinkCannotCountAgainAtClose(linkBeforeSwitch: Bool, portUse: PortUse) {
        var meter = packetMeter()
        let port = ConnectionKey.udp(localPort: 5353)
        meter.link(port, flow: flowA, app: dia, at: t0)
        meter.record(udp(port: 5353, in: 200), at: t0)
        meter.opened(flow: flowB, app: dia)
        meter.record(udp(port: 5353, in: 800), at: t0 + 1)
        if portUse != .shared {
            meter.close(flow: flowA, at: t0 + 1.5, final: UsageTotals(bytesIn: 200, bytesOut: 0))
        }
        if portUse == .reused || portUse == .closedAgain {
            let flowC = UUID()
            meter.link(port, flow: flowC, app: dia, at: t0 + 1.6)
            if portUse == .closedAgain {
                meter.record(udp(port: 5353, in: 228), at: t0 + 1.7)
                meter.close(flow: flowC, at: t0 + 1.8, final: UsageTotals(bytesIn: 200, bytesOut: 0))
            }
        }
        if !linkBeforeSwitch { meter.packetsActive = false }
        meter.link(port, flow: flowB, app: dia, at: t0 + 2)
        meter.packetsActive = false
        meter.recordFlowTotals(flow: flowB, bytesIn: 400, bytesOut: 0)
        meter.close(flow: flowB, at: t0 + 3, final: UsageTotals(bytesIn: 800, bytesOut: 0))
        let expected: Bytes = portUse == .closedAgain ? 1_228 : 1_000
        #expect(meter.drain(at: t0 + 4)[dia]?.total == expected)
    }

    @Test func aFlowOpenedAfterPacketsStopCannotInheritHeadersFromAnEarlierFlow() {
        var meter = packetMeter()
        let port = ConnectionKey.udp(localPort: 5353)
        meter.link(port, flow: flowA, app: dia, at: t0)
        meter.record(udp(port: 5353, in: 800), at: t0 + 1)
        meter.packetsActive = false
        meter.opened(flow: flowB, app: dia)
        meter.close(flow: flowA, at: t0 + 2, final: UsageTotals(bytesIn: 772, bytesOut: 0))
        meter.link(port, flow: flowB, app: dia, at: t0 + 3)
        meter.close(flow: flowB, at: t0 + 4, final: UsageTotals(bytesIn: 600, bytesOut: 0))
        #expect(meter.drain(at: t0 + 5)[dia]?.total == 1_400)
    }

    @Test func aUDPFlowOpenedAfterTheLastCloseStartsANewCount() {
        var meter = packetMeter()
        let port = ConnectionKey.udp(localPort: 5353)
        meter.link(port, flow: flowA, app: dia, at: t0)
        meter.record(udp(port: 5353, in: 800), at: t0 + 1)
        meter.close(flow: flowA, at: t0 + 2)
        meter.opened(flow: flowB, app: dia)
        meter.link(port, flow: flowB, app: dia, at: t0 + 3)
        meter.packetsActive = false
        meter.recordFlowTotals(flow: flowB, bytesIn: 400, bytesOut: 0)
        meter.close(flow: flowB, at: t0 + 4, final: UsageTotals(bytesIn: 800, bytesOut: 0))
        #expect(meter.drain(at: t0 + 5)[dia]?.total == 1_200)
    }

    @Test(arguments: [false, true])
    func aSharedUDPCloseSurvivesARoundTripBetweenCounters(siblingFirst: Bool) {
        var meter = TrafficMeter()
        let port = ConnectionKey.udp(localPort: 5353)
        for flow in [flowA, flowB] {
            meter.link(port, flow: flow, app: dia, at: t0)
            meter.recordFlowTotals(flow: flow, bytesIn: 100, bytesOut: 0)
        }
        #expect(meter.drain(at: t0 + 1)[dia]?.total == 200)
        meter.packetsActive = true
        meter.record(udp(port: 5353, in: 400), at: t0 + 2)
        meter.record(udp(port: 5353, in: 400), at: t0 + 3)
        meter.packetsActive = false
        meter.recordFlowTotals(flow: flowA, bytesIn: 500, bytesOut: 0)
        if siblingFirst { meter.recordFlowTotals(flow: flowB, bytesIn: 500, bytesOut: 0) }
        meter.close(flow: flowA, at: t0 + 4, final: UsageTotals(bytesIn: 700, bytesOut: 0))
        meter.close(flow: flowB, at: t0 + 5, final: UsageTotals(bytesIn: 500, bytesOut: 0))
        #expect(meter.drain(at: t0 + 6)[dia]?.total == 1_000)
    }

    @Test func aLateUDPReportCanOnlyReleaseTheBytesWithheldInThatDirection() {
        var meter = packetMeter()
        let port = ConnectionKey.udp(localPort: 5353)
        meter.link(port, flow: flowA, app: dia, at: t0)
        meter.link(port, flow: flowB, app: dia, at: t0)
        meter.record(udp(port: 5353, in: 800), at: t0 + 1)
        meter.packetsActive = false
        meter.recordFlowTotals(flow: flowA, bytesIn: 400, bytesOut: 0)
        meter.close(flow: flowA, at: t0 + 2, final: UsageTotals(bytesIn: 600, bytesOut: 0))
        #expect(meter.drain(at: t0 + 3)[dia]?.total == 800)
        meter.recordFlowTotals(flow: flowB, bytesIn: 700, bytesOut: 160)
        meter.recordFlowTotals(flow: flowB, bytesIn: 700, bytesOut: 160)
        meter.close(flow: flowB, at: t0 + 4, final: UsageTotals(bytesIn: 700, bytesOut: 160))
        #expect(meter.drain(at: t0 + 5) == [dia: UsageTotals(bytesIn: 200, bytesOut: 0)])
    }

    @Test func aDifferentAppCannotClaimThePacketsOfAClosedUDPFlow() {
        var meter = packetMeter()
        let port = ConnectionKey.udp(localPort: 5353)
        let other = AppKey.identifier("other")
        meter.link(port, flow: flowB, app: other, at: t0)
        meter.link(port, flow: flowA, app: dia, at: t0)
        meter.record(udp(port: 5353, in: 800), at: t0 + 1)
        meter.packetsActive = false
        meter.recordFlowTotals(flow: flowA, bytesIn: 400, bytesOut: 0)
        meter.close(flow: flowA, at: t0 + 2, final: UsageTotals(bytesIn: 600, bytesOut: 0))
        meter.close(flow: flowB, at: t0 + 3, final: UsageTotals(bytesIn: 400, bytesOut: 0))
        #expect(meter.drain(at: t0 + 4) == [dia: UsageTotals(bytesIn: 800, bytesOut: 0)])
    }

    @Test(arguments: [false, true])
    func aSharedUDPCloseCannotMoveBytesToAnotherPlanOrCounter(planChanged: Bool) {
        var meter = packetMeter()
        let port = ConnectionKey.udp(localPort: 5353)
        meter.link(port, flow: flowA, app: dia, at: t0)
        meter.link(port, flow: flowB, app: dia, at: t0)
        meter.record(udp(port: 5353, in: 800), at: t0 + 1)
        meter.packetsActive = false
        meter.recordFlowTotals(flow: flowA, bytesIn: 400, bytesOut: 0)
        meter.close(flow: flowA, at: t0 + 2, final: UsageTotals(bytesIn: 600, bytesOut: 0))
        #expect(meter.drain(at: t0 + 3, includingUnlinked: planChanged)[dia]?.total == 800)
        if !planChanged {
            meter.packetsActive = true
            meter.packetsActive = false
        }
        meter.recordFlowTotals(flow: flowB, bytesIn: 400, bytesOut: 0)
        meter.close(flow: flowB, at: t0 + 4, final: UsageTotals(bytesIn: 400, bytesOut: 0))
        #expect(meter.drain(at: t0 + 5).isEmpty)
    }

    @Test(arguments: [false, true])
    func aReportFromAPauseCannotConsumeAnotherFlowsPackets(closing: Bool) {
        var meter = packetMeter()
        let port = ConnectionKey.udp(localPort: 5353)
        meter.link(port, flow: flowA, app: dia, at: t0)
        _ = meter.drain(at: t0 + 1, includingUnlinked: true)
        meter.link(port, flow: flowB, app: dia, at: t0 + 2)
        meter.record(udp(port: 5353, in: 800), at: t0 + 3)
        if closing {
            meter.close(flow: flowA, at: t0 + 4, final: UsageTotals(bytesIn: 800, bytesOut: 0))
        } else {
            meter.recordFlowTotals(flow: flowA, bytesIn: 800, bytesOut: 0)
        }
        meter.packetsActive = false
        meter.recordFlowTotals(flow: flowB, bytesIn: 400, bytesOut: 0)
        meter.recordFlowTotals(flow: flowB, bytesIn: 800, bytesOut: 0)
        #expect(meter.drain(at: t0 + 5)[dia]?.total == 800)
    }

    @Test func oldPacketsDoNotReduceNewUsageAfterAPause() {
        var meter = packetMeter()
        meter.link(key, flow: flowA, app: dia, at: t0)
        meter.record(tcp(in: 2_000), at: t0 + 1)
        #expect(meter.drain(at: t0 + 2, includingUnlinked: true)[dia]?.total == 2_000)
        meter.packetsActive = false
        for bytes in [500, 2_000, 2_100] as [Bytes] {
            meter.recordFlowTotals(flow: flowA, bytesIn: bytes, bytesOut: 0)
        }
        #expect(meter.drain(at: t0 + 3)[dia]?.total == 100)
    }

    @Test func aCounterSwitchAfterResumingKeepsTheRemainingPacketBytes() {
        var meter = packetMeter()
        meter.link(key, flow: flowA, app: dia, at: t0)
        _ = meter.drain(at: t0 + 1, includingUnlinked: true)
        meter.recordFlowTotals(flow: flowA, bytesIn: 100, bytesOut: 0)
        meter.record(tcp(in: 800), at: t0 + 2)
        meter.packetsActive = false
        meter.recordFlowTotals(flow: flowA, bytesIn: 400, bytesOut: 0)
        meter.recordFlowTotals(flow: flowA, bytesIn: 900, bytesOut: 0)
        #expect(meter.drain(at: t0 + 3)[dia]?.total == 800)
        meter.recordFlowTotals(flow: flowA, bytesIn: 1_100, bytesOut: 0)
        #expect(meter.drain(at: t0 + 4)[dia]?.total == 200)
    }

    @Test func aSecondCounterSwitchKeepsTheUnreportedPacketBytes() {
        var meter = TrafficMeter()
        meter.link(key, flow: flowA, app: dia, at: t0)
        for index in 1...2 {
            meter.packetsActive = true
            meter.record(tcp(in: 600), at: t0 + Double(index))
            meter.packetsActive = false
            meter.recordFlowTotals(flow: flowA, bytesIn: Bytes(index) * 200, bytesOut: 0)
            #expect(meter.drain(at: t0 + Double(index))[dia]?.total == 600)
        }
        meter.recordFlowTotals(flow: flowA, bytesIn: 1_300, bytesOut: 50)
        #expect(meter.drain(at: t0 + 3)[dia] == UsageTotals(bytesIn: 100, bytesOut: 50))
    }

    @Test func aDelayedReportAfterANetworkChangeCannotStartTheNewPlansCount() {
        var meter = TrafficMeter()
        meter.link(key, flow: flowA, app: dia, at: t0)
        meter.recordFlowTotals(flow: flowA, bytesIn: 100, bytesOut: 20)
        #expect(meter.drain(at: t0 + 1, includingUnlinked: true)[dia]?.total == 120)
        meter.recordFlowTotals(flow: flowA, bytesIn: 400, bytesOut: 50)
        meter.recordFlowTotals(flow: flowA, bytesIn: 400, bytesOut: 50)
        meter.recordFlowTotals(flow: flowA, bytesIn: 900, bytesOut: 100)
        #expect(meter.drain(at: t0 + 2).isEmpty)
        meter.recordFlowTotals(flow: flowA, bytesIn: 1_050, bytesOut: 140)
        #expect(meter.drain(at: t0 + 3)[dia] == UsageTotals(bytesIn: 150, bytesOut: 40))
    }

    @Test(arguments: [false, true], [false, true])
    func aNewFlowInFallbackCanReuseAUDPPort(previousClosed: Bool, latePacket: Bool) {
        var meter = TrafficMeter()
        meter.packetsActive = true
        let port = ConnectionKey.udp(localPort: 5353)
        meter.link(port, flow: flowA, app: dia, at: t0)
        meter.record(udp(port: 5353, in: 100), at: t0 + 1)
        if previousClosed { meter.close(flow: flowA, at: t0 + 1.1) }
        meter.packetsActive = false
        meter.opened(flow: flowB, app: dia)
        if latePacket {
            meter.record(udp(port: 5353, in: 520), at: t0 + 1.5)
        }
        meter.link(port, flow: flowB, app: dia, at: t0 + 2)
        meter.close(flow: flowB, at: t0 + 3, final: UsageTotals(bytesIn: 520, bytesOut: 60))
        #expect(meter.drain(at: t0 + 4)[dia] == UsageTotals(bytesIn: 620, bytesOut: 60))
    }

    @Test func aPacketDuringTheCloseGraceCannotCountAgainOnAReusedUDPPort() {
        var meter = packetMeter()
        let port = ConnectionKey.udp(localPort: 5353)
        meter.link(port, flow: flowA, app: dia, at: t0)
        meter.close(flow: flowA, at: t0 + 1)
        meter.record(udp(port: 5353, in: 520), at: t0 + 2)
        meter.packetsActive = false
        meter.opened(flow: flowB, app: claude)
        meter.link(port, flow: flowB, app: claude, at: t0 + 3)
        meter.close(flow: flowB, at: t0 + 4, final: UsageTotals(bytesIn: 520, bytesOut: 0))
        #expect(meter.drain(at: t0 + 5).values.map(\.total).reduce(0, +) == 520)
    }

    @Test func statisticsNeverMoveEarlierUsageAcrossAPlanChangeOrPause() {
        var meter = TrafficMeter()
        meter.link(key, flow: flowA, app: claude, at: t0)
        meter.recordFlowTotals(flow: flowA, bytesIn: 100, bytesOut: 20)
        #expect(meter.drain(at: t0 + 1, includingUnlinked: true)[claude]?.total == 120)
        meter.recordFlowTotals(flow: flowA, bytesIn: 100, bytesOut: 20)
        meter.recordFlowTotals(flow: flowA, bytesIn: 500, bytesOut: 160)
        #expect(meter.drain(at: t0 + 2).isEmpty)
        meter.recordFlowTotals(flow: flowA, bytesIn: 600, bytesOut: 170)
        #expect(meter.drain(at: t0 + 3).isEmpty)
        meter.recordFlowTotals(flow: flowA, bytesIn: 700, bytesOut: 180)
        #expect(meter.drain(at: t0 + 4, includingUnlinked: true)[claude]?.total == 110)
        meter.close(flow: flowA, at: t0 + 5, final: UsageTotals(bytesIn: 900, bytesOut: 190))
        #expect(meter.drain(at: t0 + 6).isEmpty)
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
        let shared = SharedMeter(packetMeter())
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
