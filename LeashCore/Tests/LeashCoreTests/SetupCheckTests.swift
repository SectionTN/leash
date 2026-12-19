import Foundation
import Testing

@testable import LeashCore

struct SetupCheckTests {
    let sample = SampleDay()
    let version = BundleVersion(short: "1.0", build: "42")

    @Test func aFailedFirstCheckOffersARetryWithoutGuessingTheInstalledVersion() {
        let failure = ExtensionPhase.unknown.afterCheckFailure(wrongFolder: false)
        #expect(failure == .checkFailed)
        #expect(failure.afterCheckFailure(wrongFolder: false) == failure)
        #expect(SetupCheck.installation(failure, version: nil).action == .retryExtensionCheck)
        #expect(failure.afterCheckFailure(wrongFolder: true) == .wrongFolder)
        #expect(failure.afterCheck(enabledCount: 1, waiting: false, now: sample.now) == .active)
        for known in [ExtensionPhase.active, .waitingForApproval(since: sample.now), .needsRestart] {
            #expect(known.afterCheckFailure(wrongFolder: false) == known)
        }
    }

    @Test func extensionAndConnectionRetriesHaveDistinctSpokenLabels() throws {
        let check = try #require(SetupCheck.installation(.checkFailed, version: nil).action)
        let connect = try #require(SetupCheck.connection(reachable: false, extensionActive: true).action)
        #expect(check.title == connect.title)
        #expect(check.accessibilityLabel.localizedCaseInsensitiveContains("extension"))
        #expect(check.accessibilityLabel != connect.accessibilityLabel)
    }

    @Test func aRepeatedCheckFailureStillLetsTheUserRequestInstallation() {
        let first = ExtensionPhase.unknown.afterCheckFailure(wrongFolder: false)
        let phase = first.afterCheckFailure(wrongFolder: false)
        let check = SetupCheck.installation(phase, version: nil)
        #expect(check.action == .retryExtensionCheck)
        #expect(check.secondaryAction == .install)
        #expect(phase.isActive == nil)
        let off = SetupCheck.filter(configured: true, enabled: false, extensionActive: phase.isActive, reachable: false)
        #expect(off.action == nil)
        let on = SetupCheck.filter(configured: true, enabled: true, extensionActive: phase.isActive, reachable: false)
        #expect(on.action == .turnOff)
        for other in [ExtensionPhase.unknown, .active, .installing, .needsRestart, .wrongFolder, .notInstalled] {
            #expect(SetupCheck.installation(other, version: nil).secondaryAction == nil)
        }
        #expect(SetupCheck.connection(reachable: false, extensionActive: true).secondaryAction == nil)
    }

    @Test func competingRegistrationsLeaveTheServiceAloneUntilOneBuildRemains() {
        for phase in [ExtensionPhase.unknown, .active, .waitingForApproval(since: sample.now)] {
            #expect(phase.afterCheck(enabledCount: 2, waiting: true, now: sample.now) == nil)
            #expect(phase.afterCheck(enabledCount: 1, waiting: true, now: sample.now) == .active)
        }
    }

    @Test func cancellingApprovalRestoresInstallWithoutRestartingTheWaitOnEachPoll() {
        let waiting = ExtensionPhase.waitingForApproval(since: sample.now)
        let later = sample.now.addingTimeInterval(90)
        #expect(ExtensionPhase.unknown.afterCheck(enabledCount: 0, waiting: true, now: sample.now) == waiting)
        #expect(waiting.afterCheck(enabledCount: 0, waiting: true, now: later) == waiting)
        let cancelled = waiting.afterCheck(enabledCount: 0, waiting: false, now: later)
        #expect(cancelled == .notInstalled)
        #expect(cancelled.flatMap { SetupCheck.installation($0, version: nil).action } == .install)
    }

    @Test func aMissingRegistrationPreservesInstallationInstructions() {
        for phase in [ExtensionPhase.needsRestart, .wrongFolder, .failed("denied")] {
            #expect(phase.afterCheck(enabledCount: 0, waiting: false, now: sample.now) == phase)
        }
        #expect(ExtensionPhase.active.afterCheck(enabledCount: 0, waiting: false, now: sample.now) == .notInstalled)
    }

    @Test func anActiveInstallationShowsItsVersionAndReinstall() {
        #expect(
            SetupCheck.installation(.active, version: version)
                == SetupCheck(
                    title: "Leash in System Settings", detail: "On · version 1.0 (42)", health: .ok, action: .reinstall)
        )
        #expect(SetupCheck.installation(.active, version: nil).detail == "On")
    }

    @Test func aFailedInstallationOffersItsFix() {
        let fixes: [(ExtensionPhase, SetupCheck.Action?)] = [
            (.notInstalled, .install), (.waitingForApproval(since: sample.now), .openSystemSettings),
            (.wrongFolder, .showInFinder), (.failed("denied"), .installAgain), (.needsRestart, nil),
        ]
        for (phase, fix) in fixes {
            let row = SetupCheck.installation(phase, version: version)
            #expect(row.health == .problem)
            #expect(row.action == fix)
        }
        #expect(SetupCheck.installation(.unknown, version: nil).health == .checking)
        #expect(SetupCheck.installation(.installing, version: nil).health == .checking)
    }

    @Test func leashTurnsOnOnlyOnceItIsInstalled() {
        #expect(
            SetupCheck.filter(configured: true, enabled: true, extensionActive: true, reachable: true)
                == SetupCheck(title: "Counting and blocking", detail: "On", health: .ok, action: .turnOff))
        let off = SetupCheck.filter(configured: true, enabled: false, extensionActive: true, reachable: false)
        #expect(off.detail == "Off")
        #expect(off.health == .problem)
        #expect(off.action == .turnOn)
        #expect(
            SetupCheck.filter(configured: false, enabled: false, extensionActive: false, reachable: nil).action == nil)
        #expect(
            SetupCheck.filter(configured: nil, enabled: false, extensionActive: true, reachable: nil).health
                == .checking)
    }

    @Test func setupWaitsForALiveReplyAndAlwaysAllowsTurningTheFilterOff() {
        for answer: Bool? in [nil, false, true] {
            let row = SetupCheck.filter(configured: true, enabled: true, extensionActive: true, reachable: answer)
            #expect(row.action == .turnOff)
            #expect((row.health == .ok) == (answer == true))
            #expect((row.health == .checking) == (answer == nil))
        }
    }

    @Test func anOlderReplyCannotCompleteSetupDuringReplacement() {
        let row = SetupCheck.filter(configured: true, enabled: true, extensionActive: nil, reachable: true)
        #expect(row.health != .ok)
        #expect(row.action == .turnOff)
    }

    @Test func aNewInstallationRequiresItsOwnServiceAndSnapshot() {
        var connection = FilterConnection()
        let old = connection.beginCheck()
        connection.reset(installedBuild: "42")
        let staleSnapshot = connection.finish(old, reachable: true)
        #expect(!staleSnapshot)
        #expect(connection.reachable == nil)
        let next = connection.beginCheck()
        let staleVersion = connection.accepts("Leash Filter 420", for: next)
        #expect(!staleVersion)
        let earlySnapshot = connection.finish(next, reachable: true)
        #expect(!earlySnapshot)
        let failedSnapshot = connection.finish(next, reachable: false)
        #expect(failedSnapshot)
        #expect(connection.reachable == false)
        let retry = connection.beginCheck()
        let newVersion = connection.accepts("Leash Filter 42", for: retry)
        #expect(newVersion)
        #expect(connection.reachable == false)
        let newSnapshot = connection.finish(retry, reachable: true)
        #expect(newSnapshot)
        #expect(connection.reachable == true)
        let lateFailure = connection.finish(next, reachable: false)
        #expect(!lateFailure)
        #expect(connection.reachable == true)
    }

    @Test func turningOnWaitsForANewSnapshotWithoutForgettingAnUpgrade() {
        var connection = FilterConnection()
        let before = connection.beginCheck()
        let beforeEnabling = connection.finish(before, reachable: true)
        #expect(beforeEnabling)
        connection.reset()
        #expect(connection.reachable == nil)
        let earlierSnapshot = connection.finish(before, reachable: true)
        #expect(!earlierSnapshot)
        connection.reset(installedBuild: "12")
        connection.reset()
        #expect(connection.expectedBuild == "12")
        let pending = connection.beginCheck()
        let current = connection.beginCheck()
        let earlierPing = connection.accepts("Leash Filter 12", for: pending)
        #expect(!earlierPing)
        let latestPing = connection.accepts("Leash Filter 12", for: current)
        #expect(latestPing)
        #expect(connection.expectedBuild == "12")
        let confirmed = connection.finish(current, reachable: true)
        #expect(confirmed)
        #expect(connection.expectedBuild == nil)
    }

    @Test func anInterruptedUpgradeNeedsAnotherPingBeforeAcceptingASnapshot() {
        for reset in [true, false] {
            var connection = FilterConnection()
            connection.reset(installedBuild: "12")
            let first = connection.beginCheck()
            let accepted = connection.accepts("Leash Filter 12", for: first)
            #expect(accepted)
            if reset {
                connection.reset()
                #expect(!connection.isCurrent(first))
                let oldSnapshot = connection.finish(first, reachable: true)
                #expect(!oldSnapshot)
            } else {
                let failed = connection.finish(first, reachable: false)
                #expect(failed)
            }
            let retry = connection.beginCheck()
            let unverified = connection.finish(retry, reachable: true)
            #expect(!unverified)
            #expect(connection.expectedBuild == "12")
            let verified = connection.accepts("Leash Filter 12", for: retry)
            #expect(verified)
            let snapshot = connection.finish(retry, reachable: true)
            #expect(snapshot)
            #expect(connection.reachable == true)
        }
    }

    @Test func onlyFallbackCountingOffersARetry() {
        var snapshot = sample.snapshot
        #expect(
            SetupCheck.counting(snapshot, reachable: true)
                == SetupCheck(title: "Counting", detail: "Exact", health: .ok, action: nil))
        snapshot.counting = .statistics
        #expect(
            SetupCheck.counting(snapshot, reachable: true)
                == SetupCheck(
                    title: "Counting", detail: "Some usage may be missing", health: .problem, action: .retryCounting))
        let actions: [SetupCheck.Action] = [.installAgain, .retryExtensionCheck, .retryCounting, .retryConnection]
        #expect(Set(actions.map(\.accessibilityLabel)).count == actions.count)
    }

    @Test func countingOffAPlanIsNoProblem() {
        var snapshot = sample.snapshot
        snapshot.counting = .off
        #expect(SetupCheck.counting(snapshot, reachable: true).detail == "Paused")
        snapshot.planID = nil
        #expect(SetupCheck.counting(snapshot, reachable: true).detail == "Only on a data plan's network")
        #expect(SetupCheck.counting(snapshot, reachable: true).health == .ok)
    }

    @Test func countingIsUnknownWhileLeashIsSilent() {
        #expect(SetupCheck.counting(sample.snapshot, reachable: false).health == .unknown)
        #expect(SetupCheck.counting(sample.snapshot, reachable: false).detail == "Unknown until Leash responds")
        #expect(SetupCheck.counting(nil, reachable: nil).health == .checking)
    }

    @Test func connectionOffersTryAgainOnlyWhenItCanHelp() {
        #expect(
            SetupCheck.connection(reachable: true, extensionActive: true)
                == SetupCheck(title: "Connection", detail: "Leash is responding", health: .ok, action: nil))
        #expect(
            SetupCheck.connection(reachable: false, extensionActive: true)
                == SetupCheck(
                    title: "Connection", detail: "Leash stopped responding", health: .problem,
                    action: .retryConnection))
        #expect(SetupCheck.connection(reachable: false, extensionActive: false).action == nil)
        #expect(SetupCheck.connection(reachable: nil, extensionActive: true).health == .checking)
    }

    @Test func voiceOverReadsTheRowAsOneSentence() {
        #expect(
            SetupCheck.installation(.active, version: version).accessibilityLabel
                == "Leash in System Settings: On, version 1.0 (42)")
    }

    @Test func actionsReadAsButtons() {
        let actions: [SetupCheck.Action] = [
            .reinstall, .install, .installAgain, .openSystemSettings, .showInFinder, .turnOn, .turnOff,
            .retryExtensionCheck, .retryCounting, .retryConnection,
        ]
        #expect(
            actions.map(\.title) == [
                "Reinstall", "Install", "Try Again", "Open System Settings", "Show in Finder", "Turn On Leash",
                "Turn Off Leash", "Try Again", "Try Again", "Try Again",
            ])
    }
}
