import Foundation
import Testing

@testable import LeashCore

struct SetupCheckTests {
    let sample = SampleDay()
    let version = BundleVersion(short: "1.0", build: "42")

    @Test func anActiveInstallationShowsItsVersionAndReinstall() {
        #expect(
            SetupCheck.installation(.active, version: version)
                == SetupCheck(
                    title: "Leash in System Settings", detail: "On · version 1.0", health: .ok, action: .reinstall))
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
            SetupCheck.filter(configured: true, enabled: true, extensionActive: true)
                == SetupCheck(title: "Counting and blocking", detail: "On", health: .ok, action: .turnOff))
        let off = SetupCheck.filter(configured: true, enabled: false, extensionActive: true)
        #expect(off.detail == "Off")
        #expect(off.health == .problem)
        #expect(off.action == .turnOn)
        #expect(SetupCheck.filter(configured: false, enabled: false, extensionActive: false).action == nil)
        #expect(SetupCheck.filter(configured: nil, enabled: false, extensionActive: true).health == .checking)
    }

    @Test func countingReadsExactOrLow() {
        var snapshot = sample.snapshot
        #expect(
            SetupCheck.counting(snapshot, reachable: true)
                == SetupCheck(title: "Counting", detail: "Exact", health: .ok, action: nil))
        snapshot.counting = .statistics
        #expect(
            SetupCheck.counting(snapshot, reachable: true)
                == SetupCheck(
                    title: "Counting", detail: "Counts may be a little low", health: .problem, action: .retryCounting))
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
                == "Leash in System Settings: On, version 1.0")
    }

    @Test func actionsReadAsButtons() {
        let actions: [SetupCheck.Action] = [
            .reinstall, .install, .installAgain, .openSystemSettings, .showInFinder, .turnOn, .turnOff,
            .retryCounting, .retryConnection,
        ]
        #expect(
            actions.map(\.title) == [
                "Reinstall", "Install", "Try Again", "Open System Settings", "Show in Finder", "Turn On Leash",
                "Turn Off Leash", "Try Again", "Try Again",
            ])
    }
}
