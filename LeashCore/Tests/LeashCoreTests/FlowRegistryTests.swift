import Foundation
import Testing

@testable import LeashCore

struct FlowRegistryTests {
    let claude = AppKey.identifier("com.anthropic.claude-code")
    let dia = AppKey.signed(team: "DIA", identifier: "company.thebrowser.dia")
    let flowA = UUID()
    let flowB = UUID()
    let flowC = UUID()

    let paused = decideKeptUnidentified(onPlan: true, undecided: false, networkNamed: true, blocking: false)
    let blocking = decideKeptUnidentified(onPlan: true, undecided: false, networkNamed: true, blocking: true)
    let planUnknown = decideKeptUnidentified(onPlan: false, undecided: true, networkNamed: false, blocking: true)
    let networkLost = decideKeptUnidentified(onPlan: false, undecided: false, networkNamed: false, blocking: true)
    let offPlan = decideKeptUnidentified(onPlan: false, undecided: false, networkNamed: true, blocking: true)

    @Test func repeatedClosedReportsRemoveOnce() {
        var registry = FlowRegistry<String>()
        registry.register("a", id: flowA, owner: .app(claude))
        let first = registry.remove(id: flowA)
        let repeated = registry.remove(id: flowA)
        #expect(first)
        #expect(!repeated)
        #expect(registry.count == 0)
    }

    @Test func aFlowCanBeCutBeforeItsFirstOutboundByte() {
        var registry = FlowRegistry<String>()
        registry.register("a", id: flowA, owner: .app(claude))
        registry.register("u", id: flowB, owner: .unidentified)
        #expect(registry.app(for: flowA) == claude)
        #expect(registry.app(for: flowB) == nil)
        let cut = registry.applyUnidentified(blocking)
        #expect(cut == ["u"])
        registry.remove(id: flowA)
        #expect(registry.app(for: flowA) == nil)
    }

    @Test func aFlowIsCutOnlyOnce() {
        var registry = FlowRegistry<String>()
        registry.register("a", id: flowA, owner: .app(claude))
        registry.register("b", id: flowB, owner: .app(dia))
        let first = registry.takeUncut(for: claude)
        let second = registry.takeUncut(for: claude)
        let other = registry.takeUncut(for: dia)
        #expect(first == ["a"])
        #expect(second == [])
        #expect(other == ["b"])
        #expect(registry.count == 2)
    }

    @Test func aRemovedFlowIsNeverCut() {
        var registry = FlowRegistry<String>()
        registry.register("a", id: flowA, owner: .app(claude))
        registry.remove(id: flowA)
        let taken = registry.takeUncut(for: claude)
        #expect(taken == [])
    }

    @Test func appsWithUncutFlowsLeaveOnceCut() {
        var registry = FlowRegistry<String>()
        registry.register("a", id: flowA, owner: .app(claude))
        registry.register("b", id: flowB, owner: .app(dia))
        _ = registry.takeUncut(for: claude)
        #expect(registry.appsWithUncutFlows == [dia])
    }

    @Test func anUnidentifiedFlowBelongsToNoApp() {
        var registry = FlowRegistry<String>()
        registry.register("u", id: flowA, owner: .unidentified)
        let apps = registry.appsWithUncutFlows
        let underOther = registry.takeUncut(for: .other)
        #expect(registry.count == 1)
        #expect(apps == [])
        #expect(underOther == [])
    }

    @Test func unidentifiedFlowsAreCutOnceWhenBlockingResumes() {
        var registry = FlowRegistry<String>()
        registry.register("u", id: flowA, owner: .unidentified)
        registry.register("v", id: flowB, owner: .unidentified)
        registry.register("a", id: flowC, owner: .app(claude))
        let duringThePause = registry.applyUnidentified(paused)
        let resumed = registry.applyUnidentified(blocking)
        let nextTick = registry.applyUnidentified(blocking)
        #expect(duringThePause == [])
        #expect(resumed.sorted() == ["u", "v"])
        #expect(nextTick == [])
        #expect(registry.appsWithUncutFlows == [claude])
        #expect(registry.count == 3)
    }

    @Test func unidentifiedFlowsAreCutOnceThePlanIsKnown() {
        var registry = FlowRegistry<String>()
        registry.register("u", id: flowA, owner: .unidentified)
        let whileUnknown = registry.applyUnidentified(planUnknown)
        let onThePlan = registry.applyUnidentified(blocking)
        #expect(whileUnknown == [])
        #expect(onThePlan == ["u"])
    }

    @Test func unidentifiedFlowsAreForgottenOffAPlan() {
        var registry = FlowRegistry<String>()
        registry.register("u", id: flowA, owner: .unidentified)
        registry.register("a", id: flowB, owner: .app(claude))
        let offThePlan = registry.applyUnidentified(offPlan)
        let onALaterPlan = registry.applyUnidentified(blocking)
        let appFlows = registry.takeUncut(for: claude)
        #expect(offThePlan == [])
        #expect(onALaterPlan == [])
        #expect(appFlows == ["a"])
        #expect(registry.count == 1)
    }

    @Test func unidentifiedFlowsOutliveALostNetworkAndAreCutBackOnThePlan() {
        var registry = FlowRegistry<String>()
        registry.register("u", id: flowA, owner: .unidentified)
        let whileLost = registry.applyUnidentified(networkLost)
        let backOnThePlan = registry.applyUnidentified(blocking)
        #expect(whileLost == [])
        #expect(backOnThePlan == ["u"])
    }

    @Test func aClosedUnidentifiedFlowIsNeverCut() {
        var registry = FlowRegistry<String>()
        registry.register("u", id: flowA, owner: .unidentified)
        let removed = registry.remove(id: flowA)
        let taken = registry.applyUnidentified(blocking)
        #expect(removed)
        #expect(taken == [])
        #expect(registry.count == 0)
    }

    @Test func aCutUnidentifiedFlowStaysUntilItCloses() {
        var registry = FlowRegistry<String>()
        registry.register("u", id: flowA, owner: .unidentified)
        _ = registry.applyUnidentified(blocking)
        #expect(registry.count == 1)
        registry.remove(id: flowA)
        #expect(registry.count == 0)
    }
}
