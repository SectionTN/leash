import Foundation
import Testing

@testable import LeashCore

struct NetworkIDTests {
    let router = NetworkID(interfaceType: .wifi, gatewayMACBytes: [0x7e, 0x18, 0x6a, 0xc2, 0x04, 0x27])!

    @Test func networkTitleNeverRepeatsNetwork() {
        #expect(InterfaceType.wifi.networkTitle == "Wi\u{2011}Fi network")
        #expect(InterfaceType.wired.networkTitle == "Ethernet network")
        #expect(InterfaceType.other.networkTitle == "This network")
    }

    @Test func macIsLowercaseAndZeroPadded() {
        #expect(router.gatewayMAC == "7e:18:6a:c2:04:27")
    }

    @Test func wrongLengthOrZeroMacIsRejected() {
        #expect(NetworkID(interfaceType: .wifi, gatewayMACBytes: [1, 2, 3, 4, 5]) == nil)
        #expect(NetworkID(interfaceType: .wifi, gatewayMACBytes: [0, 0, 0, 0, 0, 0]) == nil)
    }

    @Test func onePlanCoversSeveralNetworks() {
        let hotspot = NetworkID(interfaceType: .wifi, gatewayMACBytes: [0x02, 0, 0, 0, 0, 0x01])!
        let elsewhere = NetworkID(interfaceType: .wired, gatewayMACBytes: [0x02, 0, 0, 0, 0, 0x02])!
        let plan = Plan(
            name: "SIM", size: 30 * .gigabyte, periodDays: 30, startDay: calendarDay("2026-11-16"),
            networks: [router, hotspot])
        #expect(plan.covers(router))
        #expect(plan.covers(hotspot))
        #expect(!plan.covers(elsewhere))
    }

    @Test func sameMacOnAnotherInterfaceTypeIsAnotherNetwork() {
        let wired = NetworkID(interfaceType: .wired, gatewayMACBytes: [0x7e, 0x18, 0x6a, 0xc2, 0x04, 0x27])!
        #expect(wired != router)
    }

    @Test func decodingNormalizesTheMacAndRejectsBadOnes() throws {
        func decode(_ mac: String) -> NetworkID? {
            try? JSONDecoder().decode(
                NetworkID.self, from: Data(#"{"interfaceType":"wifi","gatewayMAC":"\#(mac)"}"#.utf8))
        }
        #expect(decode("7E:18:6A:C2:04:27") == router)
        #expect(decode("00:00:00:00:00:00") == nil)
        #expect(decode("7e:18:6a:c2:04") == nil)
        #expect(decode("+7:18:6a:c2:04:27") == nil)
        #expect(decode("router") == nil)
        #expect(try JSONDecoder().decode(NetworkID.self, from: JSONEncoder().encode(router)) == router)
    }

    @Test func eui64LinkLocalGivesTheRoutersMAC() {
        let iPhone: [UInt8] = [0xfe, 0x80, 0, 0, 0, 0, 0, 0, 0x48, 0x35, 0x2b, 0xff, 0xfe, 0x5c, 0xc3, 0x64]
        #expect(macAddress(fromEUI64: iPhone) == [0x4a, 0x35, 0x2b, 0x5c, 0xc3, 0x64])
    }

    @Test func randomInterfaceIdentifiersGiveNoMAC() {
        let random: [UInt8] = [0xfe, 0x80, 0, 0, 0, 0, 0, 0, 0x1c, 0x76, 0x1f, 0xbe, 0x75, 0xa7, 0x8f, 0x51]
        #expect(macAddress(fromEUI64: random) == nil)
        #expect(macAddress(fromEUI64: [192, 0, 0, 1]) == nil)
    }
}
