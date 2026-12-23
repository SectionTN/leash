import Testing

@testable import LeashCore

struct SetupChecklistTests {
    func checklist(
        _ phase: ExtensionPhase = .active, filterEnabled: Bool = true, health: SetupCheck.Health = .ok,
        hasPlan: Bool = true, skippedPlan: Bool = false
    ) -> SetupChecklist {
        SetupChecklist(
            phase: phase, filterEnabled: filterEnabled, filterHealth: health, hasPlan: hasPlan,
            skippedPlan: skippedPlan)
    }

    @Test func theFirstOpenStepIsTheCurrentOne() {
        let fresh = checklist(.notInstalled, filterEnabled: false, health: .problem, hasPlan: false)
        #expect(fresh.steps.map(\.state) == [.current, .later, .later])
        #expect(
            fresh.steps.map(\.title) == [
                "Turn on Leash in System Settings", "Allow Leash to filter network content", "Add your data plan",
            ])
        #expect(!fresh.isDone && !fresh.isUnderWay)

        let started = checklist(filterEnabled: false, health: .problem, hasPlan: false)
        #expect(started.steps.map(\.state) == [.done, .current, .later])
        #expect(started.steps[0].title == "The Leash extension is on")
        #expect(!started.isDone && started.isUnderWay)

        let planLeft = checklist(hasPlan: false)
        #expect(planLeft.steps.map(\.state) == [.done, .done, .current])
        #expect(planLeft.steps[1].title == "The filter is on and responding")
    }

    @Test func aPlanOrASkipFinishesTheLastStep() {
        #expect(checklist().isDone)
        #expect(checklist().steps[2].title == "Your data plan is added")
        #expect(checklist(hasPlan: false, skippedPlan: true).isDone)
        #expect(checklist(hasPlan: false, skippedPlan: true).steps[2].title == "Skipped for now")
        #expect(!checklist(hasPlan: false).isDone)
    }

    @Test func aStepDoneOutOfTurnStaysDone() {
        let steps = checklist(.notInstalled, filterEnabled: false, health: .problem).steps
        #expect(steps.map(\.state) == [.current, .later, .done])
    }

    @Test func theTitlesSayWhatIsWrong() {
        #expect(checklist(.checkFailed, filterEnabled: false).steps[0].title == "Check the Leash extension")
        #expect(checklist(health: .checking).steps[1].title == "Connect to Leash")
    }

    /// Turning the filter off is what helps then, so that step opens beside the first one.
    @Test func aFilterLeftOnWithoutItsExtensionNeedsTheUser() {
        let steps = checklist(.notInstalled, health: .problem).steps
        #expect(steps.map(\.state) == [.current, .current, .done])
        #expect(steps[1].title == "The network filter is on")
    }
}
