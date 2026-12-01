import Foundation
import Testing

@testable import LeashCore

struct FlowRegistryTests {
    let claude = AppKey.identifier("com.anthropic.claude-code")
    let dia = AppKey.signed(team: "DIA", identifier: "company.thebrowser.dia")
    let flowA = UUID()
    let flowB = UUID()

    @Test func repeatedClosedReportsRemoveOnce() {
        var registry = FlowRegistry<String>()
        registry.register("a", id: flowA, app: claude)
        let first = registry.remove(id: flowA)
        let repeated = registry.remove(id: flowA)
        #expect(first)
        #expect(!repeated)
        #expect(registry.count == 0)
    }

    @Test func aFlowIsCutOnlyOnce() {
        var registry = FlowRegistry<String>()
        registry.register("a", id: flowA, app: claude)
        registry.register("b", id: flowB, app: dia)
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
        registry.register("a", id: flowA, app: claude)
        registry.remove(id: flowA)
        let taken = registry.takeUncut(for: claude)
        #expect(taken == [])
    }

    @Test func appsWithUncutFlowsLeaveOnceCut() {
        var registry = FlowRegistry<String>()
        registry.register("a", id: flowA, app: claude)
        registry.register("b", id: flowB, app: dia)
        _ = registry.takeUncut(for: claude)
        #expect(registry.appsWithUncutFlows == [dia])
    }
}
