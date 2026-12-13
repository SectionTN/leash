import Testing

@testable import LeashCore

struct DecisionTests {
    let fresh = UsageContext(
        todayBytes: 100 * .megabyte, todayLimit: .gigabyte, appTodayBytes: 10 * .megabyte, appLimit: nil)
    let spent = UsageContext(todayBytes: .gigabyte, todayLimit: .gigabyte, appTodayBytes: 10 * .megabyte, appLimit: nil)

    @Test func offThePlanEverythingPasses() {
        #expect(decide(state: nil, onPlan: false, usage: spent) == .pass)
        #expect(decide(state: .blocked, onPlan: false, usage: spent) == .pass)
    }

    @Test func unknownAndBlockedAppsAreDropped() {
        #expect(decide(state: nil, onPlan: true, usage: fresh) == .drop(.unknown))
        #expect(decide(state: .blocked, onPlan: true, usage: fresh) == .drop(.blocked))
    }

    @Test func allowedAppsAreWatchedUntilTheAllowanceRunsOut() {
        #expect(decide(state: .allowed, onPlan: true, usage: fresh) == .watch)
        #expect(decide(state: .allowed, onPlan: true, usage: spent) == .drop(.allowance))
    }

    @Test func essentialAppsOutliveTheAllowance() {
        #expect(decide(state: .essential, onPlan: true, usage: spent) == .watch)
    }

    @Test func countOnlyWatchesANewApp() {
        #expect(decide(state: nil, onPlan: true, blocking: false, usage: spent) == .watch)
    }

    @Test func countOnlyWatchesABlockedAppOverItsLimit() {
        var usage = spent
        usage.appLimit = 200 * .megabyte
        usage.appTodayBytes = 300 * .megabyte
        #expect(decide(state: .blocked, onPlan: true, blocking: false, usage: usage) == .watch)
    }

    @Test func countOnlyStillPassesOffThePlan() {
        #expect(decide(state: nil, onPlan: false, blocking: false, usage: spent) == .pass)
    }

    @Test func anUnidentifiedFlowIsDroppedWhileBlockingOnAPlan() {
        #expect(decideUnidentified(onPlan: true, undecided: false, blocking: true) == .drop(.unknown))
    }

    @Test func anUnidentifiedFlowIsWatchedDuringAPause() {
        #expect(decideUnidentified(onPlan: true, undecided: false, blocking: false) == .watch)
    }

    @Test func anUnidentifiedFlowIsWatchedUntilThePlanIsKnown() {
        #expect(decideUnidentified(onPlan: false, undecided: true, blocking: true) == .watch)
        #expect(decideUnidentified(onPlan: false, undecided: true, blocking: false) == .watch)
    }

    @Test func anUnidentifiedFlowPassesOffAPlan() {
        #expect(decideUnidentified(onPlan: false, undecided: false, blocking: true) == .pass)
        #expect(decideUnidentified(onPlan: false, undecided: false, blocking: false) == .pass)
    }

    @Test func keptUnidentifiedFlowsAreDecidedAsANewOne() {
        #expect(
            decideKeptUnidentified(onPlan: true, undecided: false, networkNamed: true, blocking: true)
                == .drop(.unknown))
        #expect(decideKeptUnidentified(onPlan: true, undecided: false, networkNamed: true, blocking: false) == .watch)
        #expect(decideKeptUnidentified(onPlan: false, undecided: true, networkNamed: false, blocking: true) == .watch)
        #expect(decideKeptUnidentified(onPlan: false, undecided: false, networkNamed: true, blocking: true) == .pass)
    }

    @Test func keptUnidentifiedFlowsOutliveALostNetwork() {
        #expect(decideKeptUnidentified(onPlan: false, undecided: false, networkNamed: false, blocking: true) == .watch)
        #expect(decideKeptUnidentified(onPlan: false, undecided: false, networkNamed: false, blocking: false) == .watch)
    }

    @Test func allowAndCountTreatsANewAppAsAllowed() {
        #expect(decide(state: nil, onPlan: true, newApps: .allowAndCount, usage: fresh) == .watch)
        #expect(decide(state: nil, onPlan: true, newApps: .allowAndCount, usage: spent) == .drop(.allowance))
        #expect(decide(state: nil, onPlan: true, newApps: .block, usage: fresh) == .drop(.unknown))
        #expect(decide(state: nil, onPlan: true, usage: fresh) == .drop(.unknown))
        #expect(decide(state: .blocked, onPlan: true, newApps: .allowAndCount, usage: fresh) == .drop(.blocked))
        #expect(decide(state: nil, onPlan: false, newApps: .allowAndCount, usage: spent) == .pass)
        #expect(decide(state: nil, onPlan: true, blocking: false, newApps: .allowAndCount, usage: spent) == .watch)
    }

    @Test func appLimitStopsEvenEssentialApps() {
        var usage = fresh
        usage.appLimit = 500 * .megabyte
        usage.appTodayBytes = 500 * .megabyte
        #expect(decide(state: .essential, onPlan: true, usage: usage) == .drop(.appLimit))
        #expect(decide(state: .allowed, onPlan: true, usage: usage) == .drop(.appLimit))
        usage.appTodayBytes = 499 * .megabyte
        #expect(decide(state: .essential, onPlan: true, usage: usage) == .watch)
    }

    @Test func topUpsRaiseTheLimitsTheyArePartOf() {
        let topped = UsageContext(
            todayBytes: .gigabyte, todayLimit: .gigabyte + .defaultTopUp, appTodayBytes: 0, appLimit: nil)
        #expect(decide(state: .allowed, onPlan: true, usage: topped) == .watch)
    }
}
