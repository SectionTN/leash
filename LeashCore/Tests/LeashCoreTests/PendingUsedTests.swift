import Foundation
import Testing

@testable import LeashCore

struct PendingUsedTests {
    let plan = UUID()
    let other = UUID()
    let typed = Date(timeIntervalSince1970: 1_000_000)

    @Test func aFigureWaitsUntilTheExtensionReportsItsPlan() {
        var pending = PendingUsed()
        pending.hold(12 * .gigabyte, for: plan, at: typed)
        #expect(pending.take(onPlan: nil, hasPeriod: false, at: typed + 1) == nil)
        #expect(pending.take(onPlan: plan, hasPeriod: false, at: typed + 2) == nil)
        #expect(pending.take(onPlan: plan, hasPeriod: true, at: typed + 3) == 12 * .gigabyte)
    }

    @Test func aFigureIsAppliedOnce() {
        var pending = PendingUsed()
        pending.hold(.gigabyte, for: plan, at: typed)
        #expect(pending.take(onPlan: plan, hasPeriod: true, at: typed) == .gigabyte)
        #expect(pending.take(onPlan: plan, hasPeriod: true, at: typed + 1) == nil)
    }

    @Test func anotherPlanLeavesTheFigureWaiting() {
        var pending = PendingUsed()
        pending.hold(.gigabyte, for: plan, at: typed)
        #expect(pending.take(onPlan: other, hasPeriod: true, at: typed + 1) == nil)
        #expect(pending.take(onPlan: plan, hasPeriod: true, at: typed + 2) == .gigabyte)
    }

    @Test func aFigureTooOldToBeTrueIsDropped() {
        var pending = PendingUsed()
        pending.hold(.gigabyte, for: plan, at: typed)
        #expect(pending.take(onPlan: plan, hasPeriod: true, at: typed + PendingUsed.lifetime) == nil)
        #expect(pending == PendingUsed())
    }

    @Test func aNewerFigureReplacesTheOneWaiting() {
        var pending = PendingUsed()
        pending.hold(.gigabyte, for: plan, at: typed)
        pending.hold(2 * .gigabyte, for: plan, at: typed + 5)
        #expect(pending.take(onPlan: plan, hasPeriod: true, at: typed + 6) == 2 * .gigabyte)
    }
}
