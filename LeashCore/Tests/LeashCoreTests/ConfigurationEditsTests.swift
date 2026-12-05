import Foundation
import Testing

@testable import LeashCore

struct ConfigurationEditsTests {
    let sample = SampleDay()
    let usb = NetworkID(interfaceType: .wired, gatewayMACBytes: [0x3e, 0x22, 0xfb, 0x10, 0x6c, 0x64])!

    var secondPlan: Plan {
        Plan(
            id: UUID(uuidString: "0B2C6E7A-3D41-4F5E-9A8B-1C2D3E4F5A6B")!, name: "Router", size: 100 * .gigabyte,
            periodDays: 30, startDay: calendarDay("2026-11-03"), networks: [usb])
    }

    @Test func oneStateForManyAppsKeepsTheirLimits() {
        var configuration = sample.configuration
        configuration.setState(.blocked, for: [sample.xcode, sample.node], plan: sample.planID)
        #expect(
            configuration.rules[sample.planID]?[sample.xcode] == AppRule(state: .blocked, dailyLimit: 200 * .megabyte))
        #expect(
            configuration.rules[sample.planID]?[sample.node] == AppRule(state: .blocked, dailyLimit: 50 * .megabyte))
        configuration.setState(nil, for: [sample.node], plan: sample.planID)
        #expect(configuration.rules[sample.planID]?[sample.node] == nil)
    }

    @Test func aLimitKeepsTheStateOrAllows() {
        var configuration = sample.configuration
        configuration.setLimit(10 * .megabyte, for: [sample.slack, sample.dropbox], plan: sample.planID)
        #expect(
            configuration.rules[sample.planID]?[sample.slack] == AppRule(state: .blocked, dailyLimit: 10 * .megabyte))
        #expect(
            configuration.rules[sample.planID]?[sample.dropbox] == AppRule(state: .allowed, dailyLimit: 10 * .megabyte))
    }

    @Test func aTopUpGoesToItsPlanAndDay() {
        var configuration = sample.configuration
        configuration.addTopUp(500 * .megabyte, plan: sample.planID, app: sample.xcode, day: calendarDay("2026-12-01"))
        #expect(
            configuration.topUps == [
                TopUp(planID: sample.planID, day: calendarDay("2026-12-01"), app: sample.xcode, bytes: 500 * .megabyte)
            ])
    }

    @Test func anEditForARemovedPlanChangesNothing() {
        var configuration = sample.configuration
        let removed = secondPlan.id
        configuration.setState(.blocked, for: [sample.safari], plan: removed)
        configuration.setLimit(.megabyte, for: [sample.safari], plan: removed)
        configuration.addTopUp(.megabyte, plan: removed, app: nil, day: calendarDay("2026-12-01"))
        #expect(configuration == sample.configuration)
    }

    @Test func aNetworkBelongsToOnePlan() {
        var configuration = sample.configuration
        configuration.plans.append(secondPlan)
        let before = configuration
        let takenByTheOther = configuration.addNetwork(sample.network, to: secondPlan.id)
        #expect(!takenByTheOther)
        #expect(configuration == before)
        configuration.plans.removeAll { $0.id == secondPlan.id }
        let added = configuration.addNetwork(usb, to: sample.planID)
        #expect(added)
        #expect(configuration.plans.first?.networks == [sample.network, usb])
    }

    @Test func thePlansLastNetworkStays() {
        var configuration = sample.configuration
        let removedTheLast = configuration.removeNetwork(sample.network, from: sample.planID)
        #expect(!removedTheLast)
        #expect(configuration.plans.first?.networks == [sample.network])
        let added = configuration.addNetwork(usb, to: sample.planID)
        let removed = configuration.removeNetwork(sample.network, from: sample.planID)
        #expect(added)
        #expect(removed)
        #expect(configuration.plans.first?.networks == [usb])
    }

    @Test func removingAPlanDropsItsRulesAndTopUps() {
        var configuration = sample.configuration
        configuration.plans.append(secondPlan)
        configuration.rules[secondPlan.id] = [sample.safari: AppRule(state: .allowed)]
        configuration.addTopUp(.megabyte, plan: sample.planID, app: nil, day: calendarDay("2026-12-01"))
        configuration.addTopUp(.megabyte, plan: secondPlan.id, app: nil, day: calendarDay("2026-12-01"))
        configuration.removePlan(sample.planID)
        #expect(configuration.plans.map(\.id) == [secondPlan.id])
        #expect(configuration.rules[sample.planID] == nil)
        #expect(configuration.rules[secondPlan.id] != nil)
        #expect(configuration.topUps.map(\.planID) == [secondPlan.id])
    }

    @Test func aDateEditKeepsThisPeriodsCorrection() {
        let plan = Plan(
            id: sample.planID, name: "iPhone hotspot", size: 30 * .gigabyte, periodDays: 30,
            startDay: calendarDay("2026-11-14"), networks: [sample.network],
            correction: UsageCorrection(periodStart: calendarDay("2026-11-14"), bytes: 2 * .gigabyte))
        let moved = plan.edited(
            name: plan.name, size: plan.size, periodDays: 30, startDay: calendarDay("2026-11-16"), on: sample.now,
            calendar: sample.utc)
        #expect(moved.correction == UsageCorrection(periodStart: calendarDay("2026-11-16"), bytes: 2 * .gigabyte))
        #expect(moved.id == plan.id)
        #expect(moved.networks == plan.networks)
        #expect(moved.startDay == calendarDay("2026-11-16"))
    }

    @Test func anOldPeriodsCorrectionIsDropped() {
        let plan = Plan(
            id: sample.planID, name: "iPhone hotspot", size: 30 * .gigabyte, periodDays: 30,
            startDay: calendarDay("2026-11-14"), networks: [sample.network],
            correction: UsageCorrection(periodStart: calendarDay("2026-10-15"), bytes: 2 * .gigabyte))
        let edited = plan.edited(
            name: "Phone", size: 40 * .gigabyte, periodDays: 30, startDay: calendarDay("2026-11-14"), on: sample.now,
            calendar: sample.utc)
        #expect(edited.correction == nil)
        #expect(edited.name == "Phone")
        #expect(edited.size == 40 * .gigabyte)
    }
}
