import Foundation
import Testing

@testable import LeashCore

struct PlanNetworksTests {
    let sample = SampleDay()
    let usb = NetworkID(interfaceType: .wired, gatewayMACBytes: [0x3e, 0x22, 0xfb, 0x10, 0x6c, 0x64])!
    let secondRouter = NetworkID(interfaceType: .wifi, gatewayMACBytes: [0x02, 0x00, 0x00, 0x00, 0x00, 0x01])!

    var router: Plan {
        Plan(
            id: UUID(uuidString: "0B2C6E7A-3D41-4F5E-9A8B-1C2D3E4F5A6B")!, name: "Home 4G router",
            size: 100 * .gigabyte, periodDays: 30, startDay: calendarDay("2026-11-03"), networks: [usb])
    }

    @Test func rowsSayWhichNetworkTheMacIsOn() {
        let rows = sample.plan.with(networks: [sample.network, usb]).networkRows(current: sample.network)
        #expect(rows.map(\.network) == [usb, sample.network])
        #expect(rows.map(\.name) == ["Ethernet", "Wi\u{2011}Fi"])
        #expect(rows.map(\.detail) == [nil, "on now"])
        #expect(rows.map(\.isCurrent) == [false, true])
        #expect(rows.map(\.canRemove) == [true, true])
    }

    @Test func theLastNetworkStays() {
        let rows = sample.plan.networkRows(current: sample.network)
        #expect(rows.map(\.canRemove) == [false])
        #expect(!sample.plan.canRemove(sample.network))
        let two = sample.plan.with(networks: [sample.network, usb])
        #expect(two.canRemove(usb))
        #expect(!two.canRemove(secondRouter))
    }

    @Test func twoNetworksWithOneNameShowTheirRouters() {
        let plan = sample.plan.with(networks: [sample.network, secondRouter, usb])
        let rows = plan.networkRows(current: sample.network)
        #expect(rows.map(\.network) == [usb, secondRouter, sample.network])
        #expect(rows.map(\.detail) == [nil, "Router 02:00:00:00:00:01", "Router a4:83:e7:2b:91:1c · on now"])
    }

    @Test func onlyANetworkWithoutAPlanCanJoinOne() {
        var configuration = sample.configuration
        configuration.plans.append(router)
        let cable = NetworkID(interfaceType: .wired, gatewayMACBytes: [0x3e, 0x22, 0xfb, 0x10, 0x6c, 0x65])!
        #expect(configuration.plans(accepting: cable).map(\.id) == [sample.planID, router.id])
        #expect(configuration.plans(accepting: sample.network).isEmpty)
        #expect(configuration.plans(accepting: usb).isEmpty)
        #expect(FilterConfiguration.empty.plans(accepting: cable).isEmpty)
    }
}
