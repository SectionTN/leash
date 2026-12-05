import Foundation
import Testing

@testable import LeashCore

struct AddPlanOfferTests {
    let sample = SampleDay()
    let cable = NetworkID(interfaceType: .wired, gatewayMACBytes: [0x3e, 0x22, 0xfb, 0x10, 0x6c, 0x64])!

    /// The sample snapshot moved to another network, or to none.
    func snapshot(on network: NetworkID?) -> FilterSnapshot {
        var snapshot = sample.snapshot
        snapshot.network = network
        snapshot.planID = nil
        return snapshot
    }

    @Test func aNetworkWithoutAPlanCanGetOne() {
        let offer = AddPlanOffer(status: .notPlan(cable), snapshot: snapshot(on: cable), plans: [sample.plan])
        #expect(offer == .offered(cable))
        #expect(offer.isOffered)
    }

    @Test func aNetworkWithAPlanSaysSo() throws {
        let status = LeashStatus.onPlan(try #require(sample.digest()))
        let offer = AddPlanOffer(status: status, snapshot: sample.snapshot, plans: [sample.plan])
        #expect(offer == .notOffered(reason: "This network has a data plan"))
        #expect(!offer.isOffered)
    }

    @Test func aPauseStillOffersThePlanlessNetwork() {
        let paused = LeashStatus.paused(Pause(mode: .full))
        #expect(AddPlanOffer(status: paused, snapshot: snapshot(on: cable), plans: [sample.plan]) == .offered(cable))
    }

    @Test func withoutANetworkTheReasonIsTheStatus() {
        let none = snapshot(on: nil)
        #expect(
            AddPlanOffer(status: .notConnected, snapshot: none, plans: [])
                == .notOffered(reason: "You're not connected"))
        #expect(
            AddPlanOffer(status: .unidentified, snapshot: none, plans: [])
                == .notOffered(reason: "Leash can't identify this network"))
        #expect(AddPlanOffer(status: .checkingNetwork, snapshot: none, plans: []) == .notOffered(reason: nil))
    }

    @Test func whileLeashDoesNotAnswerNothingIsOffered() {
        #expect(AddPlanOffer(status: .unreachable, snapshot: nil, plans: [sample.plan]) == .notOffered(reason: nil))
        #expect(AddPlanOffer(status: .filterOff, snapshot: nil, plans: []) == .notOffered(reason: nil))
    }
}
