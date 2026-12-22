import Foundation
import Testing

@testable import LeashCore

struct ExtensionUpdateTests {
    func version(_ build: String) -> BundleVersion { version("1.0", build) }

    func version(_ short: String, _ build: String) -> BundleVersion { BundleVersion(short: short, build: build) }

    @Test func developmentBuildsSortBetweenTheStoreBuildsAroundThem() {
        #expect(BundleVersion.order(version("4"), version("4.1797375160")) == .orderedAscending)
        #expect(BundleVersion.order(version("4.1797375160"), version("5")) == .orderedAscending)
        #expect(BundleVersion.order(version("4.1797375160"), version("4.1797375161")) == .orderedAscending)
        #expect(BundleVersion.order(version("1797375160"), version("4")) == .orderedDescending)
    }

    @Test func theMarketingVersionComesBeforeTheBuild() {
        #expect(BundleVersion.order(version("1.1", "3"), version("1.0", "99")) == .orderedDescending)
        #expect(BundleVersion.order(version("1.0", "10"), version("1.0", "9")) == .orderedDescending)
    }

    @Test func missingPartsCountAsZero() {
        #expect(BundleVersion.order(version("1.0", "4"), version("1.0.0", "4.0")) == .orderedSame)
        #expect(BundleVersion.order(version("1", "4"), version("1.0.1", "4")) == .orderedAscending)
    }

    @Test func versionsOutsideApplesFormatHaveNoOrder() {
        for odd in ["", "4.x", "1.0b1", "4..1", "1.2.3.4", "-1", " 4"] {
            #expect(BundleVersion.order(version(odd), version("4")) == nil)
            #expect(BundleVersion.order(version(odd, "4"), version("4")) == nil)
        }
    }

    @Test func launchReplacesOnlyOneApprovedOlderExtension() {
        let embedded = version("5")
        #expect(ExtensionUpdate.atLaunch(enabled: [version("4")], waiting: false, embedded: embedded))
        // A first install explains itself in setup, so launch never starts one.
        #expect(!ExtensionUpdate.atLaunch(enabled: [], waiting: false, embedded: embedded))
        #expect(!ExtensionUpdate.atLaunch(enabled: [version("3"), version("4")], waiting: false, embedded: embedded))
        #expect(!ExtensionUpdate.atLaunch(enabled: [version("4")], waiting: true, embedded: embedded))
        #expect(!ExtensionUpdate.atLaunch(enabled: [version("4")], waiting: false, embedded: nil))
    }

    @Test func launchLeavesTheSameNewerOrUnorderedBuildAlone() {
        let embedded = version("5")
        #expect(!ExtensionUpdate.atLaunch(enabled: [version("5")], waiting: false, embedded: embedded))
        #expect(!ExtensionUpdate.atLaunch(enabled: [version("6")], waiting: false, embedded: embedded))
        #expect(!ExtensionUpdate.atLaunch(enabled: [version("1797375160")], waiting: false, embedded: embedded))
        #expect(!ExtensionUpdate.atLaunch(enabled: [version("5b")], waiting: false, embedded: embedded))
    }

    @Test func aNewerBuildAlwaysReplacesTheInstalledOne() {
        for (userStarted, allowOlder) in [(false, false), (true, false), (false, true)] {
            #expect(
                ExtensionUpdate.allowsReplacement(
                    of: version("4"), with: version("5"), userStarted: userStarted, allowOlder: allowOlder))
        }
    }

    @Test func theSameOrAnUnorderedBuildIsReplacedOnlyWhenTheUserAsks() {
        for installed in [version("5"), version("5b")] {
            #expect(
                !ExtensionUpdate.allowsReplacement(
                    of: installed, with: version("5"), userStarted: false, allowOlder: false))
            #expect(
                ExtensionUpdate.allowsReplacement(
                    of: installed, with: version("5"), userStarted: true, allowOlder: false))
        }
    }

    @Test func anOlderBuildReplacesTheInstalledOneOnlyWhenForced() {
        let installed = version("6")
        #expect(
            !ExtensionUpdate.allowsReplacement(of: installed, with: version("5"), userStarted: true, allowOlder: false))
        #expect(
            ExtensionUpdate.allowsReplacement(of: installed, with: version("5"), userStarted: true, allowOlder: true))
    }

    @Test func theSetupRowShowsAnUpdateWithoutLosingTheWorkingExtension() {
        let installed = version("4")
        let updating = SetupCheck.installation(.active, version: installed, update: .updating(version("5")))
        #expect(updating.detail == "Updating to version 1.0 (5)…")
        #expect(updating.health == .checking)
        #expect(updating.action == nil)

        let waiting = SetupCheck.installation(.active, version: installed, update: .waitingForApproval)
        #expect(waiting.health == .problem)
        #expect(waiting.action == .openSystemSettings)

        let restart = SetupCheck.installation(.active, version: installed, update: .needsRestart)
        #expect(restart.detail.hasPrefix("On · version 1.0 (4)"))
        #expect(restart.action == nil)

        let failed = SetupCheck.installation(.active, version: installed, update: .failed)
        #expect(failed.detail.hasPrefix("On · version 1.0 (4)"))
        #expect(failed.action == .installAgain)
    }

    @Test func anOlderCopyOffersNoReinstallOverANewerExtension() {
        let row = SetupCheck.installation(.active, version: version("6"), update: .newerInstalled)
        #expect(row.health == .ok)
        #expect(row.action == nil)
        #expect(row.detail.contains("1.0 (6)"))
    }

    @Test func anUpdateMattersOnlyWhileTheExtensionIsOn() {
        for phase in [ExtensionPhase.notInstalled, .needsRestart, .failed("x")] {
            #expect(
                SetupCheck.installation(phase, version: nil, update: .failed)
                    == SetupCheck.installation(phase, version: nil))
        }
    }

    @Test func aCopyOutsideApplicationsPointsToFinderWithoutLosingTheExtension() {
        let row = SetupCheck.installation(.active, version: version("4"), update: .wrongFolder)
        #expect(row.detail.hasPrefix("On · version 1.0 (4)"))
        #expect(row.action == .showInFinder)
    }

    @Test func replacingAWorkingExtensionNeverMovesThePhaseOffActive() {
        let now = Date(timeIntervalSince1970: 0)
        let embedded = version("5")
        func after(_ outcome: ActivationOutcome) -> ActivationResult {
            ExtensionPhase.active.after(outcome, replacingActive: true, embedded: embedded, now: now)
        }
        #expect(after(.completed) == ActivationResult(phase: .active, update: nil))
        #expect(after(.afterReboot) == ActivationResult(phase: nil, update: .needsRestart))
        #expect(after(.needsApproval) == ActivationResult(phase: nil, update: .waitingForApproval))
        #expect(after(.failed("denied", wrongFolder: false)) == ActivationResult(phase: nil, update: .failed))
        #expect(after(.failed("folder", wrongFolder: true)) == ActivationResult(phase: nil, update: .wrongFolder))
        #expect(after(.refused(kept: version("6"))) == ActivationResult(phase: .active, update: .newerInstalled))
    }

    @Test func aFirstInstallKeepsReportingThroughThePhase() {
        let now = Date(timeIntervalSince1970: 0)
        func after(_ outcome: ActivationOutcome, from phase: ExtensionPhase = .installing) -> ActivationResult {
            phase.after(outcome, replacingActive: false, embedded: version("5"), now: now)
        }
        #expect(after(.completed) == ActivationResult(phase: .active, update: nil))
        #expect(after(.afterReboot) == ActivationResult(phase: .needsRestart, update: nil))
        #expect(after(.needsApproval) == ActivationResult(phase: .waitingForApproval(since: now), update: nil))
        let waiting = ExtensionPhase.waitingForApproval(since: Date(timeIntervalSince1970: -60))
        #expect(after(.needsApproval, from: waiting) == ActivationResult(phase: nil, update: nil))
        #expect(after(.failed("denied", wrongFolder: false)) == ActivationResult(phase: .failed("denied"), update: nil))
        #expect(after(.failed("folder", wrongFolder: true)) == ActivationResult(phase: .wrongFolder, update: nil))
        // An extension this copy declined to replace is still the one macOS runs.
        #expect(after(.refused(kept: version("6"))) == ActivationResult(phase: .active, update: .newerInstalled))
    }

    @Test func aCheckClearsWhatTheInstalledBuildNoLongerExplains() {
        let embedded = version("5")
        func check(
            _ current: ExtensionUpdateState?, _ installed: BundleVersion?, waiting: Bool = false
        ) -> ExtensionUpdateState? {
            ExtensionUpdateState.afterCheck(current, installed: installed, embedded: embedded, waiting: waiting)
        }
        #expect(check(nil, version("6")) == .newerInstalled)
        #expect(check(.failed, version("5")) == nil)
        #expect(check(.waitingForApproval, version("5"), waiting: true) == nil)
        #expect(check(.newerInstalled, version("4")) == nil)
        #expect(check(.updating(embedded), version("4")) == nil)
        for kept in [ExtensionUpdateState.failed, .wrongFolder] {
            #expect(check(kept, version("4")) == kept)
        }
        #expect(check(.failed, nil) == nil)
    }

    @Test func approvalComesFromWhatMacOSReportsSoItSurvivesARelaunch() {
        let embedded = version("5")
        #expect(
            ExtensionUpdateState.afterCheck(nil, installed: version("4"), embedded: embedded, waiting: true)
                == .waitingForApproval)
        #expect(
            ExtensionUpdateState.afterCheck(.failed, installed: version("4"), embedded: embedded, waiting: true)
                == .waitingForApproval)
        // Once nothing waits, a denied or withdrawn approval stops showing.
        #expect(
            ExtensionUpdateState.afterCheck(
                .waitingForApproval, installed: version("4"), embedded: embedded, waiting: false) == nil)
    }

    @Test func aPendingRestartWaitsForTheRestart() {
        let embedded = version("5")
        for installed in [version("4"), version("5"), nil] {
            #expect(
                ExtensionUpdateState.afterCheck(.needsRestart, installed: installed, embedded: embedded, waiting: true)
                    == .needsRestart)
        }
    }
}
