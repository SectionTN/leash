import Foundation
import Testing

@testable import LeashCore

struct NotificationRelevanceTests {
    let sample = SampleDay()
    var today: CalendarDay { calendarDay("2026-12-01") }
    func input(_ status: LeashStatus) -> MomentInput {
        MomentInput(
            status: status, configuration: sample.configuration, isExpensive: true,
            turnedOffByLeash: false, surfaceVisible: false, enabled: Set(MomentKind.allCases))
    }

    @Test func aGroupedAlertCannotDescribeAppsAlreadyHandled() throws {
        let app = AppKey.named("Photos")
        var snapshot = sample.snapshot
        snapshot.blockedAttempts[app] = sample.now
        let digest = try #require(sample.digest(snapshot))
        let alert = Moment.newApps(plan: sample.planID, planName: sample.plan.name, apps: [sample.dropbox, app])
        let target = try JSONDecoder.leash.decode(MomentTarget.self, from: JSONEncoder.leash.encode(alert.target))
        var current = input(.onPlan(digest))
        #expect(target.isCurrent(in: current, today: today))
        current.configuration.setState(.allowed, for: [app], plan: sample.planID)
        #expect(!target.isCurrent(in: current, today: today))
        current.configuration = sample.configuration
        current.enabled.remove(.newApps)
        #expect(!target.isCurrent(in: current, today: today))
    }

    @Test func newAlertForTheSameDayDoesNotGetRemovedWithAnOlderWarning() throws {
        let warning = Moment.eightyPercent(
            plan: sample.planID, planName: sample.plan.name, left: 200 * .megabyte, day: today)
        let stopped = Moment.usedUp(plan: sample.planID, planName: sample.plan.name, day: today)
        var digest = try #require(sample.digest())
        digest.used = digest.limit
        var delivered = DeliveredMoments()
        delivered.record(warning.target, id: warning.requestIdentifier)
        let changed = input(.onPlan(digest))
        #expect(delivered.obsolete(in: changed, today: today, replacing: [stopped.requestIdentifier]).isEmpty)
        delivered.record(stopped.target, id: stopped.requestIdentifier)
        #expect(delivered.obsolete(in: changed, today: today).isEmpty)
        digest.limit += 200 * .megabyte
        #expect(delivered.obsolete(in: input(.onPlan(digest)), today: today) == [stopped.requestIdentifier])
        #expect(delivered.isEmpty)
    }

    @Test func aTopUpRetiresTheAppLimitAndARecoveryRetiresAStop() throws {
        let alert = Moment.appLimit(plan: sample.planID, app: sample.xcode, limit: 200 * .megabyte, day: today)
        var current = input(.onPlan(try #require(sample.digest())))
        #expect(alert.target.isCurrent(in: current, today: today))
        current.configuration.addTopUp(.megabyte, plan: sample.planID, app: sample.xcode, day: today)
        #expect(!alert.target.isCurrent(in: current, today: today))
        let stop = Moment.stopped(.off).target
        #expect(stop.isCurrent(in: input(.filterOff), today: today))
        #expect(!stop.isCurrent(in: current, today: today))
        #expect(!alert.target.isCurrent(in: current, today: calendarDay("2026-12-02")))
    }

    @Test func refreshingUnrelatedRulesDoesNotRetireAnAppLimit() throws {
        let alert = Moment.appLimit(plan: sample.planID, app: sample.xcode, limit: 200 * .megabyte, day: today)
        var snapshot = sample.snapshot
        for index in snapshot.apps.indices { snapshot.apps[index].cut = nil }
        let current = input(.onPlan(try #require(sample.digest(snapshot))))
        #expect(alert.target.isCurrent(in: current, today: today))
    }

    @Test func aHintExpiresOnJoiningAnotherNetworkOrAddingThePlan() {
        let hint = Moment.hotspot(sample.network).target
        var current = input(.notPlan(sample.network))
        #expect(!hint.isCurrent(in: current, today: today))
        current.configuration = .empty
        #expect(hint.isCurrent(in: current, today: today))
        current.status = .notConnected
        #expect(!hint.isCurrent(in: current, today: today))
    }

    @Test func anOlderTargetDecodesWithoutAGroup() throws {
        let legacy = Data(#"{"kind":"newApps"}"#.utf8)
        let target = try JSONDecoder.leash.decode(MomentTarget.self, from: legacy)
        #expect(target.apps == nil)
        #expect(!target.isCurrent(in: input(.notConnected), today: today))
    }
}
