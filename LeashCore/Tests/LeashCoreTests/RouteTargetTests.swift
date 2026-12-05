import Foundation
import Testing

@testable import LeashCore

struct RouteTargetTests {
    let sample = SampleDay()
    let home = Plan(
        id: UUID(uuidString: "0B2C6E7A-3D41-4F5E-9A8B-1C2D3E4F5A6B")!, name: "Home 4G router", size: 100 * .gigabyte,
        periodDays: 30, startDay: calendarDay("2026-11-03"))

    var plans: [Plan] { [sample.plan, home] }

    @Test func aRouteThatNamesAPlanOpensItsSheetBeforeLeashAnswers() {
        let target = RouteTarget.resolve(plan: home.id, editing: true, plans: plans, answered: false, current: nil)
        #expect(target == RouteTarget(pick: home.id, edit: home.id))
    }

    @Test func editingThePlanTheMacIsOnWaitsForLeashsFirstAnswer() {
        #expect(RouteTarget.resolve(plan: nil, editing: true, plans: plans, answered: false, current: nil) == nil)
    }

    @Test func onceLeashAnswersItEditsThePlanTheMacIsOn() {
        let target = RouteTarget.resolve(plan: nil, editing: true, plans: plans, answered: true, current: home.id)
        #expect(target == RouteTarget(pick: nil, edit: home.id))
    }

    @Test func offEveryPlanItOpensWithoutASheet() {
        let target = RouteTarget.resolve(plan: nil, editing: true, plans: plans, answered: true, current: nil)
        #expect(target == RouteTarget(pick: nil, edit: nil))
    }

    @Test func aPlanTheAppDoesNotHoldOpensNoSheet() {
        let lost = UUID()
        let target = RouteTarget.resolve(plan: lost, editing: true, plans: plans, answered: true, current: lost)
        #expect(target == RouteTarget(pick: lost, edit: nil))
    }

    @Test func aRouteThatDoesNotEditNeverWaits() {
        let target = RouteTarget.resolve(plan: nil, editing: false, plans: plans, answered: false, current: nil)
        #expect(target == RouteTarget(pick: nil, edit: nil))
    }
}
