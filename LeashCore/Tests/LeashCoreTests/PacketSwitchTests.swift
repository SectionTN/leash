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

    private var away: FilterSnapshot { snapshot(network: true, plan: false) }

    /// Looks every 5 seconds, as the app does, and returns how long it took to turn counting off.
    private func secondsUntilOff(
        _ packets: inout PacketSwitch, _ snapshot: FilterSnapshot, from start: Date
    ) -> TimeInterval? {
        stride(from: 0.0, through: 300, by: 5).first {
            packets.change(for: snapshot, at: start.addingTimeInterval($0)) == false
        }
    }

    @Test func aPlanTurnsCountingOnAtOnce() {
        var packets = PacketSwitch()
        #expect(packets.change(for: snapshot(network: true, plan: true), at: sample.now) == true)
    }

    /// A filter that just started reports no plan because it hasn't identified the network yet.
    @Test func anUnknownNetworkNeverTurnsCountingOff() {
        var packets = PacketSwitch()
        #expect(secondsUntilOff(&packets, snapshot(network: false, plan: false), from: sample.now) == nil)
    }

    @Test func aNetworkWithNoPlanTurnsCountingOffOnceSettled() {
        var packets = PacketSwitch()
        #expect(packets.change(for: away, at: sample.now) == nil)
        #expect(secondsUntilOff(&packets, away, from: sample.now) == PacketSwitch.settleTime)
    }

    @Test func aPlanOrAnUnknownNetworkStartsTheWaitAgain() {
        for interruption in [snapshot(network: true, plan: true), snapshot(network: false, plan: false)] {
            var packets = PacketSwitch()
            for second in stride(from: 0.0, through: 20, by: 5) {
                _ = packets.change(for: away, at: sample.now.addingTimeInterval(second))
            }
            _ = packets.change(for: interruption, at: sample.now.addingTimeInterval(25))
            #expect(
                secondsUntilOff(&packets, away, from: sample.now.addingTimeInterval(30)) == PacketSwitch.settleTime)
        }
    }

    /// Nobody watched while the Mac slept or its clock moved, and the filter may be starting again.
    @Test func sleepOrAClockChangeStartsTheWaitAgain() {
        for jump in [600.0, -600.0] {
            var packets = PacketSwitch()
            _ = packets.change(for: away, at: sample.now)
            #expect(
                secondsUntilOff(&packets, away, from: sample.now.addingTimeInterval(jump)) == PacketSwitch.settleTime)
        }
    }

    /// A filter that stopped answering or was turned on again may be starting.
    @Test func aRestartStartsTheWaitAgain() {
        var packets = PacketSwitch()
        for second in stride(from: 0.0, through: 20, by: 5) {
            _ = packets.change(for: away, at: sample.now.addingTimeInterval(second))
        }
        packets.restart()
        #expect(secondsUntilOff(&packets, away, from: sample.now.addingTimeInterval(25)) == PacketSwitch.settleTime)
    }
}
