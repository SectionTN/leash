import Foundation
import Testing

@testable import LeashCore

struct LeashStatusTests {
    let sample = SampleDay()
    let us = Locale(identifier: "en_US")

    var ready: StatusInputs {
        StatusInputs(
            extensionPhase: .active, filterConfigured: true, filterEnabled: true, reachable: true,
            snapshot: sample.snapshot, configuration: sample.configuration, connected: true, leash: nil)
    }

    @Test func onlyAStateWithAWayOutStopsTheCounting() {
        let stopped: [LeashStatus] = [.setupNeeded, .filterOff, .unreachable, .paused(Pause(mode: .full))]
        #expect(stopped.allSatisfy { $0.isStopped })
        let others: [LeashStatus] = [
            .loading, .checkingNetwork, .notConnected, .unidentified, .notPlan(sample.network),
        ]
        #expect(!others.contains { $0.isStopped })
        #expect(!LeashStatus(ready, now: sample.now, calendar: sample.utc).isStopped)
    }

    /// The sample day without Dropbox's attempt, so nothing waits for the user.
    var counting: StatusInputs {
        var inputs = ready
        inputs.snapshot?.blockedAttempts[sample.dropbox] = nil
        return inputs
    }

    func status(_ inputs: StatusInputs) -> LeashStatus {
        LeashStatus(inputs, now: sample.now, calendar: sample.utc)
    }

    @Test func setupWinsOverEverything() {
        var inputs = ready
        inputs.extensionPhase = .notInstalled
        inputs.filterEnabled = false
        inputs.reachable = false
        #expect(status(inputs) == .setupNeeded)
    }

    @Test func anUnreadFilterIsLoadingEvenWithNoPlan() {
        var inputs = ready
        inputs.filterConfigured = nil
        inputs.filterEnabled = false
        inputs.configuration = .empty
        #expect(status(inputs) == .loading)
        inputs.configuration = sample.configuration
        #expect(status(inputs) == .loading)
    }

    @Test func aFilterNeverSetUpWithNoPlanIsSetup() {
        var inputs = ready
        inputs.filterConfigured = false
        inputs.filterEnabled = false
        inputs.configuration = .empty
        #expect(status(inputs) == .setupNeeded)
    }

    @Test func aRemovedFilterWithAPlanIsFilterOffNotSetup() {
        var inputs = ready
        inputs.filterConfigured = false
        inputs.filterEnabled = false
        #expect(status(inputs) == .filterOff)
    }

    @Test func anUnknownExtensionStateIsLoading() {
        var inputs = ready
        inputs.extensionPhase = .unknown
        #expect(status(inputs) == .loading)
    }

    @Test(arguments: [false, true])
    func aFailedCheckRequiresSetupBeforeEnablingAFilter(configured: Bool) {
        var inputs = ready
        inputs.extensionPhase = .checkFailed
        inputs.filterConfigured = configured
        inputs.filterEnabled = false
        #expect(status(inputs) == .setupNeeded)
        inputs.configuration = .empty
        #expect(status(inputs) == .setupNeeded)
    }

    @Test func aFailedCheckStillLetsTheUserTurnOffAnEnabledFilter() {
        var inputs = ready
        inputs.extensionPhase = .checkFailed
        #expect(status(inputs) == .unreachable)
    }

    @Test func anEnabledFilterStillNeedsAnOffSwitchWhenTheExtensionNeedsApproval() {
        var inputs = ready
        for phase: ExtensionPhase in [
            .notInstalled, .waitingForApproval(since: sample.now), .needsRestart, .failed("Activation failed"),
        ] {
            inputs.extensionPhase = phase
            inputs.filterEnabled = true
            #expect(status(inputs) == .unreachable)
            inputs.filterEnabled = false
            #expect(status(inputs) == .setupNeeded)
        }
    }

    @Test func filterOffWinsOverUnreachable() {
        var inputs = ready
        inputs.filterEnabled = false
        inputs.reachable = false
        #expect(status(inputs) == .filterOff)
    }

    @Test func unreachableWinsOverAPause() {
        var inputs = ready
        inputs.reachable = false
        inputs.configuration.pause = Pause(mode: .full)
        #expect(status(inputs) == .unreachable)
    }

    @Test func noAnswerYetIsLoading() {
        var inputs = ready
        inputs.reachable = nil
        #expect(status(inputs) == .loading)
        inputs.reachable = true
        inputs.snapshot = nil
        #expect(status(inputs) == .loading)
    }

    @Test func aFullPauseWinsOverTheNetwork() {
        var inputs = ready
        let pause = Pause(mode: .full, until: sample.at("15:10"))
        inputs.configuration.pause = pause
        inputs.snapshot?.checkingNetwork = true
        #expect(status(inputs) == .paused(pause))
    }

    @Test func anExpiredPauseIsNotPaused() {
        var inputs = ready
        inputs.configuration.pause = Pause(mode: .full, until: sample.at("14:00"))
        guard case .onPlan = status(inputs) else { return #expect(Bool(false)) }
    }

    @Test func allowAndCountNeedsNothingFromTheUser() {
        var inputs = ready
        inputs.configuration.newApps = .allowAndCount
        #expect(status(inputs).glyph == .counting)
        #expect(!status(inputs).accessibilityLabel(locale: us).contains("new app"))
        inputs.snapshot?.serviceVersion = 1
        #expect(status(inputs).glyph == .newApps)
    }

    @Test func countOnlyStaysOnThePlan() {
        var inputs = ready
        inputs.configuration.pause = Pause(mode: .countOnly)
        guard case .onPlan(let digest) = status(inputs) else { return #expect(Bool(false)) }
        #expect(digest.countOnly)
    }

    @Test func checkingWinsOverTheNetworkFields() {
        var inputs = ready
        inputs.snapshot?.checkingNetwork = true
        inputs.snapshot?.network = nil
        #expect(status(inputs) == .checkingNetwork)
    }

    @Test func noNetworkIsNotConnectedOrUnidentified() {
        var inputs = ready
        inputs.snapshot?.network = nil
        inputs.snapshot?.planID = nil
        inputs.connected = false
        #expect(status(inputs) == .notConnected)
        inputs.connected = true
        #expect(status(inputs) == .unidentified)
    }

    @Test func aNetworkWithoutAPlanIsNotAPlan() {
        var inputs = ready
        inputs.snapshot?.planID = nil
        #expect(status(inputs) == .notPlan(sample.network))
    }

    @Test func aPlanTheConfigurationLacksIsLoading() {
        var inputs = ready
        inputs.configuration.plans = []
        #expect(status(inputs) == .loading)
    }

    @Test func onAPlanCarriesTheDigest() {
        #expect(status(ready) == .onPlan(sample.digest()!))
    }

    @Test func glyphs() {
        #expect(LeashStatus.setupNeeded.glyph == .needsAttention)
        #expect(LeashStatus.filterOff.glyph == .needsAttention)
        #expect(LeashStatus.unreachable.glyph == .needsAttention)
        #expect(LeashStatus.paused(Pause(mode: .full)).glyph == .off)
        #expect(LeashStatus.loading.glyph == .idle)
        #expect(LeashStatus.checkingNetwork.glyph == .idle)
        #expect(LeashStatus.notConnected.glyph == .idle)
        #expect(LeashStatus.unidentified.glyph == .idle)
        #expect(LeashStatus.notPlan(sample.network).glyph == .idle)
        #expect(status(counting).glyph == .counting)
        #expect(status(ready).glyph == .newApps)
    }

    @Test func countOnlyKeepsTheCountingGlyphWhenOver() {
        var inputs = ready
        inputs.configuration.pause = Pause(mode: .countOnly)
        inputs.snapshot?.todayTotal = UsageTotals(bytesIn: .gigabyte, bytesOut: 0)
        #expect(status(inputs).glyph == .counting)
        #expect(status(inputs).accessibilityLabel(locale: us) == "Leash, just counting, 0 megabytes left today")
    }

    @Test func overWinsOverNewApps() {
        var inputs = ready
        inputs.snapshot?.todayTotal = UsageTotals(bytesIn: .gigabyte, bytesOut: 0)
        #expect(status(inputs).glyph == .overAllowance)
    }

    @Test func labels() {
        #expect(status(counting).accessibilityLabel(locale: us) == "Leash, 400 megabytes left today")
        #expect(status(ready).accessibilityLabel(locale: us) == "Leash, 1 new app blocked, 400 megabytes left today")
        var two = ready
        two.snapshot?.blockedAttempts[.named("curl")] = sample.at("14:33")
        #expect(status(two).accessibilityLabel(locale: us) == "Leash, 2 new apps blocked, 400 megabytes left today")
        var over = ready
        over.snapshot?.todayTotal = UsageTotals(bytesIn: .gigabyte, bytesOut: 0)
        #expect(status(over).accessibilityLabel(locale: us) == "Leash, today's data is used up")
        var countOnly = counting
        countOnly.configuration.pause = Pause(mode: .countOnly)
        #expect(status(countOnly).accessibilityLabel(locale: us) == "Leash, just counting, 400 megabytes left today")
        #expect(LeashStatus.filterOff.accessibilityLabel(locale: us) == "Leash, off")
        #expect(LeashStatus.paused(Pause(mode: .full)).accessibilityLabel(locale: us) == "Leash, paused")
        #expect(LeashStatus.setupNeeded.accessibilityLabel(locale: us) == "Leash, needs setup")
        #expect(LeashStatus.unreachable.accessibilityLabel(locale: us) == "Leash, not responding")
        #expect(LeashStatus.notPlan(sample.network).accessibilityLabel(locale: us) == "Leash, no data plan here")
        #expect(LeashStatus.unidentified.accessibilityLabel(locale: us) == "Leash, can't identify this network")
        #expect(LeashStatus.checkingNetwork.accessibilityLabel(locale: us) == "Leash, checking this network")
        #expect(LeashStatus.notConnected.accessibilityLabel(locale: us) == "Leash, not connected")
        #expect(LeashStatus.loading.accessibilityLabel(locale: us) == "Leash")
    }

    @Test func theMenuBarNeverSaysLeashIsNewHere() throws {
        var inputs = counting
        inputs.leash = sample.leash
        inputs.snapshot?.blockedAttempts[sample.leash] = sample.at("14:30")
        guard case .onPlan(let digest) = status(inputs) else { throw StatusError.notOnPlan }
        #expect(!digest.notices.map(\.app).contains(sample.leash))
    }

    @Test func onlyAnExtensionThatNeverCutsLeashMakesItAlwaysAllowed() {
        var snapshot = sample.snapshot
        #expect(snapshot.alwaysAllowed(sample.leash) == sample.leash)
        snapshot.serviceVersion = 3
        #expect(snapshot.alwaysAllowed(sample.leash) == nil)
        #expect(snapshot.alwaysAllowed(nil) == nil)
    }

    private enum StatusError: Error { case notOnPlan }
}
