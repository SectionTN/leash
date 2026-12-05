import Foundation
import Testing

@testable import LeashCore

struct PlanSelectionTests {
    let sample = SampleDay()
    let home = Plan(
        id: UUID(uuidString: "0B2C6E7A-3D41-4F5E-9A8B-1C2D3E4F5A6B")!, name: "Home 4G router", size: 100 * .gigabyte,
        periodDays: 30, startDay: calendarDay("2026-11-03"))

    var plans: [Plan] { [sample.plan, home] }

    @Test func itFollowsThePlanTheMacIsOn() {
        var selection = PlanSelection()
        #expect(selection.resolved(plans: plans, current: home.id) == home.id)
        selection.settle(plans: plans, current: home.id)
        #expect(selection.resolved(plans: plans, current: sample.planID) == sample.planID)
    }

    @Test func offEveryPlanItKeepsThePlanShownLast() {
        var selection = PlanSelection()
        #expect(selection.resolved(plans: plans, current: nil) == sample.planID)
        selection.settle(plans: plans, current: home.id)
        #expect(selection.resolved(plans: plans, current: nil) == home.id)
    }

    @Test func aPickStaysWhenTheMacChangesPlans() {
        var selection = PlanSelection()
        selection.pick(home.id, current: sample.planID)
        #expect(selection.resolved(plans: plans, current: sample.planID) == home.id)
        #expect(selection.resolved(plans: plans, current: nil) == home.id)
    }

    @Test func pickingThePlanTheMacIsOnFollowsItAgain() {
        var selection = PlanSelection()
        selection.pick(home.id, current: sample.planID)
        selection.pick(sample.planID, current: sample.planID)
        #expect(selection.resolved(plans: plans, current: home.id) == home.id)
    }

    @Test func aPickTheMacJoinsIsFollowedFromThenOn() {
        var selection = PlanSelection()
        selection.pick(home.id, current: nil)
        selection.settle(plans: plans, current: home.id)
        #expect(selection.resolved(plans: plans, current: sample.planID) == sample.planID)
    }

    @Test func clearingThePickFollowsAgain() {
        var selection = PlanSelection()
        selection.pick(home.id, current: sample.planID)
        selection.pick(nil, current: sample.planID)
        #expect(selection.resolved(plans: plans, current: sample.planID) == sample.planID)
    }

    @Test func aRemovedPlanFallsBackToTheCurrentOneThenToNone() {
        var selection = PlanSelection()
        selection.pick(home.id, current: sample.planID)
        #expect(selection.resolved(plans: [sample.plan], current: sample.planID) == sample.planID)
        selection.settle(plans: [sample.plan], current: sample.planID)
        #expect(selection.resolved(plans: plans, current: sample.planID) == sample.planID)
        #expect(selection.resolved(plans: [], current: nil) == nil)
    }
}
