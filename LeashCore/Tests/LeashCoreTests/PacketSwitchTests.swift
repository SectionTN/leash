import Foundation
import Testing

@testable import LeashCore

struct PacketSwitchTests {
    let sample = SampleDay()

    private func snapshot(network: Bool, plan: Bool) -> FilterSnapshot {
        var snapshot = sample.snapshot
        snapshot.network = network ? sample.network : nil
        snapshot.planID = plan ? sample.snapshot.planID : nil
        return snapshot
    }

    @Test func aPlanTurnsCountingOnAtOnce() {
        var packets = PacketSwitch()
        #expect(packets.change(for: snapshot(network: true, plan: true), at: sample.now) == true)
    }

    /// A filter that just started reports no plan because it hasn't identified the network yet.
    @Test func anUnknownNetworkChangesNothing() {
        var packets = PacketSwitch()
        for second in stride(from: 0.0, through: 300, by: 5) {
            let now = sample.now.addingTimeInterval(second)
            #expect(packets.change(for: snapshot(network: false, plan: false), at: now) == nil)
        }
    }

    @Test func aNetworkWithNoPlanTurnsCountingOffOnlyOnceSettled() {
        var packets = PacketSwitch()
        let away = snapshot(network: true, plan: false)
        #expect(packets.change(for: away, at: sample.now) == nil)
        #expect(packets.change(for: away, at: sample.now.addingTimeInterval(PacketSwitch.settleTime - 1)) == nil)
        #expect(packets.change(for: away, at: sample.now.addingTimeInterval(PacketSwitch.settleTime)) == false)
    }

    @Test func aPlanOrAnUnknownNetworkStartsTheWaitAgain() {
        for interruption in [snapshot(network: true, plan: true), snapshot(network: false, plan: false)] {
            var packets = PacketSwitch()
            let away = snapshot(network: true, plan: false)
            _ = packets.change(for: away, at: sample.now)
            _ = packets.change(for: interruption, at: sample.now.addingTimeInterval(20))
            #expect(packets.change(for: away, at: sample.now.addingTimeInterval(40)) == nil)
            #expect(packets.change(for: away, at: sample.now.addingTimeInterval(70)) == false)
        }
    }

    /// A filter that stopped answering or was turned on again may be starting.
    @Test func aRestartStartsTheWaitAgain() {
        var packets = PacketSwitch()
        let away = snapshot(network: true, plan: false)
        _ = packets.change(for: away, at: sample.now)
        packets.restart()
        #expect(packets.change(for: away, at: sample.now.addingTimeInterval(40)) == nil)
    }
}
