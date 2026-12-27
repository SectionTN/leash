import Foundation
import Testing

@testable import LeashCore

struct PlanPolicyTests {
    let sample = SampleDay()

    @Test func everyPlanInheritsUntilOverriddenAndOldExtensionsKeepTheirBehavior() throws {
        var config = sample.configuration
        let other = Plan(name: "Home", size: .gigabyte, periodDays: 1, startDay: sample.plan.startDay)
        config.plans.append(other)
        config.plans[0].newApps = .allowAndCount
        var snapshot = sample.snapshot
        #expect(config.effectiveNewApps(for: snapshot) == .allowAndCount)
        #expect(config.policy(for: other.id, snapshot: snapshot) == .block)
        #expect(!snapshot.newAppsWait(for: config, at: sample.now))
        snapshot.serviceVersion = 2
        #expect(config.effectiveNewApps(for: snapshot) == .block)
        config.newApps = .allowAndCount
        config.plans[0].newApps = .block
        #expect(config.effectiveNewApps(for: snapshot) == .allowAndCount)
        snapshot.serviceVersion = 1
        #expect(config.policy(for: other.id, snapshot: snapshot) == .block)
        let saved = try JSONDecoder.leash.decode(FilterConfiguration.self, from: JSONEncoder.leash.encode(config))
        #expect(saved == config)
        #expect(saved.effectiveNewApps(for: sample.snapshot) == .block)
        #expect(saved.policy(for: other.id, snapshot: sample.snapshot) == .allowAndCount)
    }

    @Test func invalidOverrideBlocksEvenIfTheDefaultAllows() throws {
        var json = try #require(
            JSONSerialization.jsonObject(with: JSONEncoder.leash.encode(sample.plan)) as? [String: Any])
        let original = try JSONDecoder.leash.decode(Plan.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(original.newApps == nil)
        json["newApps"] = "unrecognized"
        let decoded = try JSONDecoder.leash.decode(Plan.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(decoded.newApps == .block)
    }

    @Test func editingThePlanAndCorrectingUsageKeepTheOverride() {
        var plan = sample.plan
        plan.newApps = .allowAndCount
        var draft = PlanDraft(plan: plan)
        draft.name = "Train"
        let revised = draft.revising(plan, now: sample.now, calendar: sample.utc)
        #expect(revised.with(networks: []).with(correction: nil).newApps == .allowAndCount)
        draft.newApps = nil
        #expect(draft.revising(revised, now: sample.now, calendar: sample.utc).newApps == nil)
    }

    @Test func countsOnlyNewAppsThatActuallyUsedData() throws {
        var config = sample.configuration
        config.plans[0].newApps = .allowAndCount
        var snapshot = sample.snapshot
        snapshot.apps.append(sample.line(.named("Sync"), 200))
        snapshot.apps.append(sample.line(.named("Idle"), 0))
        snapshot.apps.append(sample.line(.named("Transfer"), 1))
        let digest = try #require(sample.digest(snapshot, config))
        #expect(digest.newAppsUsingData == 2)
        #expect(digest.newAppCount == 0)
        config.plans[0].newApps = .block
        #expect(sample.digest(snapshot, config)?.newAppsUsingData == 0)
    }

    @Test func aRuleAddedDuringReviewWinsAndAnotherPlansPolicyIsUntouched() {
        var config = sample.configuration
        let other = Plan(
            name: "Home", size: .gigabyte, periodDays: 1, startDay: sample.plan.startDay, newApps: .allowAndCount)
        config.plans.append(other)
        config.newApps = .allowAndCount
        let app = AppKey.named("Sync")
        let blocked = AppKey.named("Stopped")
        let candidates = config.unruledUsage(
            [
                AppUsage(app: app, totals: UsageTotals(bytesIn: 4, bytesOut: 0)),
                AppUsage(app: blocked, totals: UsageTotals(bytesIn: 2, bytesOut: 1)),
                AppUsage(app: .other, totals: UsageTotals(bytesIn: 100, bytesOut: 0)),
                AppUsage(app: sample.dns, totals: UsageTotals(bytesIn: 100, bytesOut: 0)),
                AppUsage(app: sample.safari, totals: UsageTotals(bytesIn: 100, bytesOut: 0)),
                AppUsage(app: sample.dropbox, totals: .zero),
            ], plan: sample.planID, leash: nil)
        #expect(candidates.map(\.app) == [app, blocked])
        config.setState(.blocked, for: [blocked], plan: sample.planID)
        let previous = config
        config.newApps = .block
        config.keepAllowed(
            [sample.planID: [app, blocked, .other, sample.dns], other.id: [app]], changingFrom: previous, leash: nil)
        #expect(config.rules[sample.planID]?[app]?.state == .allowed)
        #expect(config.rules[sample.planID]?[blocked]?.state == .blocked)
        #expect(config.rules[sample.planID]?[.other] == nil)
        #expect(config.rules[other.id]?[app] == nil)
        #expect(config.plans.last?.newApps == .allowAndCount)
    }

    @Test func keepingAnAppUsesThePolicyTheOlderExtensionEnforces() {
        var config = sample.configuration
        config.plans[0].newApps = .block
        config.newApps = .allowAndCount
        var legacy = sample.snapshot
        legacy.serviceVersion = 2
        let old = config
        config.newApps = .block
        config.keepAllowed([sample.planID: [sample.dropbox]], changingFrom: old, snapshot: legacy, leash: nil)
        #expect(config.rules[sample.planID]?[sample.dropbox]?.state == .allowed)
        #expect(config.plans[0].newApps == .block)
    }

    @Test func reviewingADisconnectedPlanWaitsForItsLastWrite() {
        var snapshot = sample.snapshot
        snapshot.historyStatus = HistoryStatus()
        func source() -> PolicyReviewRequest {
            PolicyReviewRequest(plans: [sample.plan], snapshot: snapshot, now: sample.now, calendar: sample.utc)
        }
        snapshot.historyStatus?.unsavedPlans = [sample.planID]
        #expect(!source().waiting)
        snapshot.planID = nil
        let saving = source()
        #expect(saving.waiting)
        snapshot.historyStatus?.unsavedPlans = []
        #expect(!source().waiting)
        #expect(saving != source())
        let saved = source()
        snapshot.historyStatus = HistoryStatus()
        #expect(saved != source())
        snapshot.storage = .failing
        #expect(!source().waiting)
        #expect(source().sources[sample.planID] == .storageFailed)
    }

    @Test func aChangeOnlyClearsAttemptsForTheAffectedPlan() {
        var config = sample.configuration
        let other = Plan(
            name: "Office", size: .gigabyte, periodDays: 1, startDay: sample.plan.startDay, newApps: .block)
        config.plans.append(other)
        let old = config
        var blocks = PlanBlocks()
        for plan in config.plans { blocks.noteBlocked(sample.dropbox, on: plan.id, at: sample.now) }
        config.newApps = .allowAndCount
        blocks.reconfigure(from: old, to: config)
        #expect(blocks.attempts(on: sample.planID).isEmpty)
        #expect(blocks.attempts(on: other.id)[sample.dropbox] == sample.now)
    }

    @Test func unruledUsageLeavesOutLeash() {
        let usage = [AppUsage(app: sample.leash, totals: UsageTotals(bytesIn: 4, bytesOut: 0))]
        #expect(sample.configuration.unruledUsage(usage, plan: sample.planID, leash: sample.leash).isEmpty)
    }
}
