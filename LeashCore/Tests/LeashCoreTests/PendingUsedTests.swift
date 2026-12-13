import Foundation
import Testing

@testable import LeashCore

struct PendingUsedTests {
    let sample = SampleDay()
    var plan: Plan { sample.plan }
    var typed: Date { sample.now }
    var calendar: Calendar { sample.utc }
    let other = Plan(name: "Home", size: 10 * .gigabyte, periodDays: 30, startDay: calendarDay("2026-11-14"))
    var period: PeriodSnapshot? { sample.snapshot.period }

    @Test func aFigureWaitsUntilTheExtensionReportsItsPlan() {
        var pending = PendingUsed()
        pending.hold(12 * .gigabyte, for: plan, at: typed, calendar: calendar)
        #expect(pending.take(onPlan: nil, period: nil, at: typed + 1, calendar: calendar) == nil)
        #expect(pending.take(onPlan: plan.id, period: nil, at: typed + 2, calendar: calendar) == nil)
        #expect(pending.take(onPlan: plan.id, period: period, at: typed + 3, calendar: calendar) == 12 * .gigabyte)
    }

    @Test func aPollFromBeforeAScheduleEditLeavesTheNewFigureWaiting() throws {
        var pending = PendingUsed()
        let revised = plan.edited(
            name: plan.name, size: plan.size, periodDays: 7, startDay: plan.startDay, on: typed, calendar: calendar)
        pending.hold(.gigabyte, for: revised, at: typed, calendar: calendar)
        #expect(pending.take(onPlan: plan.id, period: period, at: typed, calendar: calendar) == nil)
        var reply = try #require(period)
        reply.start = calendarDay("2026-11-28")
        #expect(pending.take(onPlan: plan.id, period: reply, at: typed, calendar: calendar) == nil)
        reply.end = calendarDay("2026-12-05")
        #expect(pending.take(onPlan: plan.id, period: reply, at: typed, calendar: calendar) == .gigabyte)
    }

    @Test func aCorrectionWithoutRemovalsStillNeedsTheNewPeriodsCount() {
        let revised = plan.edited(
            name: plan.name, size: plan.size, periodDays: 7, startDay: plan.startDay, on: typed, calendar: calendar)
        var pending = PendingUsed()
        pending.hold(.gigabyte, for: revised, at: typed, calendar: calendar)
        var config = sample.configuration
        config.plans = [revised]
        let before = config
        func finish(_ snapshot: FilterSnapshot?) -> Bool {
            pending.finishEdit(
                of: revised, in: &config, removing: [], snapshot: snapshot, at: typed + 2, calendar: calendar)
        }
        #expect(!finish(nil))
        var snapshot = sample.snapshot
        #expect(!finish(snapshot))
        #expect(config == before)
        snapshot.period?.start = calendarDay("2026-11-28")
        snapshot.period?.end = calendarDay("2026-12-05")
        #expect(finish(snapshot))
        #expect(config.plans.first?.networks == revised.networks)
        #expect(config.plans.first?.correction?.periodStart == calendarDay("2026-11-28"))
        #expect(pending == PendingUsed())
    }

    @Test func removingTheCurrentNetworkWaitsForTheNewSchedulesCount() throws {
        let usb = try #require(NetworkID(interfaceType: .wired, gatewayMACBytes: [1, 2, 3, 4, 5, 6]))
        let revised = plan.edited(
            name: plan.name, size: plan.size, periodDays: 7, startDay: plan.startDay, on: typed, calendar: calendar
        ).with(networks: [sample.network, usb])
        var pending = PendingUsed()
        pending.hold(.gigabyte, for: revised, at: typed, calendar: calendar)
        var config = sample.configuration
        config.plans = [revised]
        let before = config
        var snapshot = sample.snapshot
        func finish(_ removing: Set<NetworkID>) -> Bool {
            pending.finishEdit(
                of: revised, in: &config, removing: removing, snapshot: snapshot, at: typed + 2, calendar: calendar)
        }
        #expect(!finish([sample.network]))
        snapshot.period?.start = calendarDay("2026-11-28")
        snapshot.period?.end = calendarDay("2026-12-05")
        snapshot.planID = other.id
        #expect(!finish([sample.network]))
        snapshot.planID = revised.id
        #expect(!finish([sample.network, usb]))
        snapshot.storage = .failing
        #expect(!finish([sample.network]))
        snapshot.storage = .saved
        #expect(config == before)
        config.plans = [plan]
        #expect(!finish([sample.network]))
        #expect(config.plans == [plan])
        config = before
        #expect(finish([sample.network]))
        #expect(config.plans.first?.networks == [usb])
        #expect(config.plans.first?.correction?.periodStart == calendarDay("2026-11-28"))
        #expect(pending == PendingUsed())
    }

    @Test func aQueuedFigureExpiresAtRenewalEvenIfAnOldReplyArrives() {
        var pending = PendingUsed()
        let renewal = day("2026-12-14 00:00", calendar)
        pending.hold(.gigabyte, for: plan, at: renewal - 1, calendar: calendar)
        #expect(pending.take(onPlan: plan.id, period: period, at: renewal, calendar: calendar) == nil)
        #expect(pending == PendingUsed())
    }

    @Test func aFigureIsAppliedOnce() {
        var pending = PendingUsed()
        pending.hold(.gigabyte, for: plan, at: typed, calendar: calendar)
        #expect(pending.take(onPlan: plan.id, period: period, at: typed, calendar: calendar) == .gigabyte)
        #expect(pending.take(onPlan: plan.id, period: period, at: typed + 1, calendar: calendar) == nil)
    }

    @Test func anotherPlanLeavesTheFigureWaiting() {
        var pending = PendingUsed()
        pending.hold(.gigabyte, for: plan, at: typed, calendar: calendar)
        #expect(pending.take(onPlan: other.id, period: period, at: typed + 1, calendar: calendar) == nil)
        #expect(pending.take(onPlan: plan.id, period: period, at: typed + 2, calendar: calendar) == .gigabyte)
    }

    @Test func aFigureTooOldToBeTrueIsDropped() {
        var pending = PendingUsed()
        pending.hold(.gigabyte, for: plan, at: typed, calendar: calendar)
        #expect(
            pending.take(onPlan: plan.id, period: period, at: typed + PendingUsed.lifetime, calendar: calendar) == nil)
        #expect(pending == PendingUsed())
    }

    @Test func aNewerFigureReplacesTheOneWaiting() {
        var pending = PendingUsed()
        pending.hold(.gigabyte, for: plan, at: typed, calendar: calendar)
        pending.hold(2 * .gigabyte, for: plan, at: typed + 5, calendar: calendar)
        #expect(pending.take(onPlan: plan.id, period: period, at: typed + 6, calendar: calendar) == 2 * .gigabyte)
    }

    @Test func savingFromHistoryCancelsOnlyThatPlansEarlierFigure() {
        var pending = PendingUsed()
        pending.hold(.gigabyte, for: plan, at: typed, calendar: calendar)
        pending.hold(2 * .gigabyte, for: other, at: typed, calendar: calendar)
        pending.discard(for: plan.id)
        #expect(pending.take(onPlan: plan.id, period: period, at: typed + 1, calendar: calendar) == nil)
        #expect(pending.take(onPlan: other.id, period: period, at: typed + 1, calendar: calendar) == 2 * .gigabyte)
    }
}
