import Foundation
import Testing

@testable import LeashCore

struct UpdateSessionTests {
    func network(
        planKnown: Bool = true, onPlan: Bool = false, hasPlans: Bool = true, expensive: Bool = false,
        constrained: Bool = false
    ) -> UpdateNetwork {
        UpdateNetwork(
            planKnown: planKnown, onPlan: onPlan, hasPlans: hasPlans, expensive: expensive, constrained: constrained)
    }

    @Test func anUnaskedCheckRunsOffPlanOnAFreeConnection() {
        #expect(UpdateSession.mayRunUnasked(on: network()))
    }

    @Test func noUnaskedCheckRunsOnADataPlan() {
        #expect(!UpdateSession.mayRunUnasked(on: network(onPlan: true)))
    }

    @Test func noUnaskedCheckRunsOnAConnectionMacOSMarksAsCostly() {
        #expect(!UpdateSession.mayRunUnasked(on: network(expensive: true)))
        #expect(!UpdateSession.mayRunUnasked(on: network(planKnown: false, hasPlans: false, expensive: true)))
    }

    @Test func noUnaskedCheckRunsInLowDataMode() {
        #expect(!UpdateSession.mayRunUnasked(on: network(constrained: true)))
    }

    @Test func withThePlanUnknownSomeoneWithAPlanGetsNoUnaskedCheck() {
        #expect(!UpdateSession.mayRunUnasked(on: network(planKnown: false, onPlan: false, hasPlans: true)))
    }

    @Test func withThePlanUnknownAndNoPlanSetUpAnUnaskedCheckRuns() {
        #expect(UpdateSession.mayRunUnasked(on: network(planKnown: false, hasPlans: false)))
    }

    @Test func aRefusedCheckRunsOnceTheNetworkAllowsIt() {
        var session = UpdateSession()
        session.refuseUnaskedCheck()
        let first = session.retryRefusedCheck(on: network(onPlan: true), automaticChecks: true, sessionRunning: false)
        #expect(!first)
        let then = session.retryRefusedCheck(on: network(), automaticChecks: true, sessionRunning: false)
        #expect(then)
    }

    @Test func aRefusedCheckRunsOnlyOnceWhileTheNetworkKeepsChanging() {
        var session = UpdateSession()
        session.refuseUnaskedCheck()
        let first = session.retryRefusedCheck(on: network(), automaticChecks: true, sessionRunning: false)
        #expect(first)
        let then = session.retryRefusedCheck(on: network(onPlan: true), automaticChecks: true, sessionRunning: false)
        #expect(!then)
        let again = session.retryRefusedCheck(on: network(), automaticChecks: true, sessionRunning: false)
        #expect(!again)
    }

    @Test func aRefusedCheckWaitsForAutomaticChecksToBeOn() {
        var session = UpdateSession()
        session.refuseUnaskedCheck()
        let first = session.retryRefusedCheck(on: network(), automaticChecks: false, sessionRunning: false)
        #expect(!first)
        let then = session.retryRefusedCheck(on: network(), automaticChecks: true, sessionRunning: false)
        #expect(then)
    }

    @Test func aRefusedCheckWaitsForTheUpdaterToBeIdle() {
        var session = UpdateSession()
        session.refuseUnaskedCheck()
        let first = session.retryRefusedCheck(on: network(), automaticChecks: true, sessionRunning: true)
        #expect(!first)
        let then = session.retryRefusedCheck(on: network(), automaticChecks: true, sessionRunning: false)
        #expect(then)
    }

    @Test func nothingRetriesWithoutARefusedCheck() {
        var session = UpdateSession()
        let first = session.retryRefusedCheck(on: network(), automaticChecks: true, sessionRunning: false)
        #expect(!first)
    }

    @Test func aCheckTheUserStartsReplacesTheRefusedOne() {
        var session = UpdateSession()
        session.refuseUnaskedCheck()
        session.userStartedCheck()
        let first = session.retryRefusedCheck(on: network(), automaticChecks: true, sessionRunning: false)
        #expect(!first)
    }

    @Test func theQuitForAnInstallNeedsNoQuestion() {
        var session = UpdateSession()
        session.willRelaunch()
        #expect(session.relaunching)
    }

    @Test func aCancelledInstallLetsTheNextQuitAskAgain() {
        var session = UpdateSession()
        session.willRelaunch()
        session.cycleFinished()
        #expect(!session.relaunching)
    }

    @Test func theReminderAppearsOnlyWhenLeashShowsAScheduledUpdate() {
        var session = UpdateSession()
        session.willShowUpdate(version: "1.1", updaterShowsIt: true, userStarted: false)
        #expect(session.availableVersion == nil)
        session.willShowUpdate(version: "1.1", updaterShowsIt: false, userStarted: true)
        #expect(session.availableVersion == nil)
        session.willShowUpdate(version: "1.1", updaterShowsIt: false, userStarted: false)
        #expect(session.availableVersion == "1.1")
    }

    @Test func theReminderClearsWhenTheUserLooksAtTheUpdate() {
        var session = UpdateSession()
        session.willShowUpdate(version: "1.1", updaterShowsIt: false, userStarted: false)
        session.userAttended()
        #expect(session.availableVersion == nil)
    }

    @Test func theReminderClearsWhenTheUpdateSessionEnds() {
        var session = UpdateSession()
        session.willShowUpdate(version: "1.1", updaterShowsIt: false, userStarted: false)
        session.sessionWillFinish()
        #expect(session.availableVersion == nil)
    }

    @Test func anUpdateTheUpdaterShowsReplacesTheReminder() {
        var session = UpdateSession()
        session.willShowUpdate(version: "1.1", updaterShowsIt: false, userStarted: false)
        session.willShowUpdate(version: "1.2", updaterShowsIt: true, userStarted: true)
        #expect(session.availableVersion == nil)
    }

    // MARK: The network as Leash sees it

    let sample = SampleDay()
    let cable = NetworkID(interfaceType: .wired, gatewayMACBytes: [0x3e, 0x22, 0xfb, 0x10, 0x6c, 0x64])!

    func seen(_ status: LeashStatus, _ snapshot: FilterSnapshot?, hasPlans: Bool = true) -> UpdateNetwork {
        UpdateNetwork(
            status: status, snapshot: snapshot, hasPlans: hasPlans, pathExpensive: false, pathConstrained: false)
    }

    func snapshot(on network: NetworkID?, planID: UUID?) -> FilterSnapshot {
        var snapshot = sample.snapshot
        snapshot.network = network
        snapshot.planID = planID
        return snapshot
    }

    @Test func aPauseOnAPlanNetworkCountsAsOnThePlan() {
        let network = seen(.paused(Pause(mode: .full)), snapshot(on: cable, planID: sample.plan.id))
        #expect(network.planKnown && network.onPlan)
    }

    @Test func aPauseOnANetworkWithoutAPlanLetsChecksRun() {
        let network = seen(.paused(Pause(mode: .full)), snapshot(on: cable, planID: nil))
        #expect(network.planKnown && !network.onPlan)
        #expect(UpdateSession.mayRunUnasked(on: network))
    }

    @Test func aPauseWhileTheNetworkIsUnknownLeavesThePlanUnknown() {
        #expect(!seen(.paused(Pause(mode: .full)), snapshot(on: nil, planID: nil)).planKnown)
        #expect(!seen(.paused(Pause(mode: .full)), nil).planKnown)
    }

    @Test func theOnPlanStatusCountsAsOnThePlan() throws {
        let network = seen(.onPlan(try #require(sample.digest())), sample.snapshot)
        #expect(network.planKnown && network.onPlan)
    }

    @Test func theNotPlanStatusIsOffThePlan() {
        let network = seen(.notPlan(cable), snapshot(on: cable, planID: nil))
        #expect(network.planKnown && !network.onPlan)
    }

    @Test func everyOtherStateLeavesThePlanUnknown() {
        let states: [LeashStatus] = [
            .loading, .filterOff, .unreachable, .setupNeeded, .checkingNetwork, .notConnected, .unidentified,
        ]
        for status in states {
            #expect(!seen(status, sample.snapshot).planKnown)
        }
    }

    @Test func theFiltersCostlyFlagCounts() {
        var costly = snapshot(on: cable, planID: nil)
        costly.isExpensive = true
        #expect(seen(.notPlan(cable), costly).expensive)
        #expect(!seen(.notPlan(cable), snapshot(on: cable, planID: nil)).expensive)
    }

    @Test func aPauseWhileTheFilterChecksTheNetworkLeavesThePlanUnknown() {
        var checking = snapshot(on: cable, planID: nil)
        checking.checkingNetwork = true
        #expect(!seen(.paused(Pause(mode: .full)), checking).planKnown)
    }

    @Test func macOSCostAndLowDataFlagsCarryOver() {
        let snapshot = snapshot(on: cable, planID: nil)
        let costly = UpdateNetwork(
            status: .notPlan(cable), snapshot: snapshot, hasPlans: true, pathExpensive: true, pathConstrained: false)
        let lowData = UpdateNetwork(
            status: .notPlan(cable), snapshot: snapshot, hasPlans: true, pathExpensive: false, pathConstrained: true)
        #expect(costly.expensive && !costly.constrained)
        #expect(lowData.constrained && !lowData.expensive)
    }

    @Test func theDoneScreenSwitchStartsOnUntilTheUserChooses() {
        #expect(UpdateSession.setupSwitch(choice: nil, saved: nil))
        #expect(UpdateSession.setupSwitch(choice: nil, saved: true))
        #expect(!UpdateSession.setupSwitch(choice: nil, saved: false))
    }

    @Test func theDoneScreenSwitchKeepsTheUsersFlip() {
        #expect(!UpdateSession.setupSwitch(choice: false, saved: true))
        #expect(UpdateSession.setupSwitch(choice: true, saved: false))
        #expect(!UpdateSession.setupSwitch(choice: false, saved: nil))
    }

    @Test func theBannerAsksOnlyWhileNoChoiceIsSaved() {
        #expect(UpdateSession.asksInBanner(saved: nil, status: .notConnected, setupOpen: false))
        #expect(!UpdateSession.asksInBanner(saved: false, status: .notConnected, setupOpen: false))
        #expect(!UpdateSession.asksInBanner(saved: true, status: .notConnected, setupOpen: false))
    }

    @Test func theBannerLeavesTheQuestionToSetupWhileSetupCanStillAsk() {
        #expect(!UpdateSession.asksInBanner(saved: nil, status: .setupNeeded, setupOpen: false))
        #expect(!UpdateSession.asksInBanner(saved: nil, status: .loading, setupOpen: false))
        #expect(!UpdateSession.asksInBanner(saved: nil, status: .notConnected, setupOpen: true))
    }
}
