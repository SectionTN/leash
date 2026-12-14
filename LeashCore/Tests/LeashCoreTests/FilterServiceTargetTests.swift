import Testing

@testable import LeashCore

struct FilterServiceTargetTests {
    private let bundled = BundleVersion(short: "1.0", build: "3")
    private let name = "TEAMID1234.example.filter.v1.0.b3"

    @Test func anUpdatedExtensionNeverFallsBackToTheSharedName() throws {
        let target = try #require(FilterServiceTarget(name: name, bundled: bundled, active: bundled))
        #expect(target.name == name)
        #expect(target.accepts("Leash Filter 3"))
        #expect(!target.accepts("Leash Filter 30"))
        #expect(!target.accepts("Leash Filter 2"))
    }

    @Test func theInstalledBuildCanStillAnswerBeforeAnUpdate() throws {
        let active = BundleVersion(short: "0.1", build: "1797271011")
        let legacy = "TEAMID1234.example.filter"
        let target = try #require(
            FilterServiceTarget(name: name, bundled: bundled, active: active, registeredName: legacy))
        #expect(target.name == legacy)
        #expect(target.accepts("Leash Filter 1797271011"))
        #expect(!target.accepts("Leash Filter 3"))
    }

    @Test func aDifferentReleaseWithTheSameBuildGetsItsOwnName() throws {
        let active = BundleVersion(short: "1.1", build: "3")
        let target = try #require(FilterServiceTarget(name: name, bundled: bundled, active: active))
        #expect(target.name == "TEAMID1234.example.filter.v1.1.b3")
    }

    @Test func anUnreadableManifestCanOnlySelectTheVersionedName() throws {
        let active = BundleVersion(short: "1.0", build: "4")
        let target = try #require(FilterServiceTarget(name: name, bundled: bundled, active: active))
        #expect(target.name == "TEAMID1234.example.filter.v1.0.b4")
        for wrong in ["OTHERTEAM.example.filter", name, "TEAMID1234.example.filter.v1.0.b40"] {
            #expect(FilterServiceTarget(name: name, bundled: bundled, active: active, registeredName: wrong) == nil)
        }
        #expect(
            FilterServiceTarget(
                name: name, bundled: bundled, active: bundled, registeredName: "TEAMID1234.example.filter") == nil)
    }

    @Test func aNewInstallationCanRecoverAnUnreachableReplacement() {
        var connection = FilterConnection()
        let previous = BundleVersion(short: "1.0", build: "2")
        let recovery = BundleVersion(short: "1.0", build: "4")
        connection.install(bundled, replacing: previous)
        let pending = connection.beginCheck()
        #expect(connection.target(for: previous) == nil)
        #expect(connection.target(for: nil) == nil)
        #expect(connection.target(for: bundled) == bundled)
        #expect(connection.target(for: recovery) == recovery)
        connection.follow(recovery)
        #expect(!connection.isCurrent(pending))
        #expect(connection.expectedBuild == "4")
        let next = connection.beginCheck()
        let verified = connection.accepts("Leash Filter 4", for: next)
        #expect(verified)
        let success = connection.finish(next, reachable: true)
        #expect(success)
        #expect(connection.target(for: previous) == previous)
    }

    @Test func reinstallingWhileTheOldRegistrationDisappearsStillRejectsIt() {
        var connection = FilterConnection()
        let previous = BundleVersion(short: "1.0", build: "2")
        connection.install(bundled, replacing: previous)
        connection.follow(nil)
        connection.install(bundled, replacing: nil)
        #expect(connection.target(for: previous) == nil)
        connection.install(bundled, replacing: bundled)
        #expect(connection.target(for: previous) == nil)
        #expect(connection.target(for: bundled) == bundled)
    }

    @Test func anUnknownInstallationOrInvalidNameGivesNoTarget() {
        #expect(FilterServiceTarget(name: name, bundled: bundled, active: nil) == nil)
        #expect(FilterServiceTarget(name: name + "0", bundled: bundled, active: bundled) == nil)
        #expect(FilterServiceTarget(name: ".v1.0.b3", bundled: bundled, active: bundled) == nil)
        let invalid = BundleVersion(short: "1.0", build: "")
        #expect(FilterServiceTarget(name: name, bundled: bundled, active: invalid) == nil)
    }

    @Test func removalCancelsThePendingBuildAndRejectsTheLastReply() {
        var connection = FilterConnection()
        connection.reset(installedBuild: "3")
        let check = connection.beginCheck()
        connection.removed()
        #expect(connection.expectedBuild == nil)
        #expect(connection.reachable == nil)
        #expect(!connection.isCurrent(check))
    }
}
