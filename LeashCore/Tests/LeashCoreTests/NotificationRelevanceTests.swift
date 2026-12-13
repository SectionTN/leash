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

    @Test func aBriefNetworkCheckKeepsDeliveredLimitsWithoutSendingPendingOnes() {
        let fixture = MomentTrackerTests()
        let over = fixture.status(1_000, cuts: [sample.xcode: .appLimit])
        for status: LeashStatus in [.checkingNetwork, .unreachable] {
            var tracker = MomentTracker()
            var delivered = DeliveredMoments()
            let alerts = tracker.update(input(over), now: sample.now, calendar: sample.utc)
            #expect(alerts.map(\.kind) == [.usedUp, .appLimit])
            for alert in alerts {
                delivered.record(alert.target, id: alert.requestIdentifier)
                #expect(!alert.target.isCurrent(in: input(status), today: today))
            }
            #expect(tracker.update(input(status), now: sample.now + 3, calendar: sample.utc).isEmpty)
            #expect(delivered.obsolete(in: input(status), today: today).isEmpty)
            #expect(tracker.update(input(over), now: sample.now + 6, calendar: sample.utc).isEmpty)
            #expect(delivered.obsolete(in: input(over), today: today).isEmpty)
            #expect(
                Set(delivered.obsolete(in: input(.notPlan(sample.network)), today: today))
                    == Set(alerts.map(\.requestIdentifier)))
        }
    }

    @Test func anUnconfirmedNetworkStillHonorsSettingsAndDayChanges() {
        let warning = Moment.eightyPercent(plan: sample.planID, planName: sample.plan.name, left: 1, day: today)
        let limit = Moment.appLimit(plan: sample.planID, app: sample.xcode, limit: 200 * .megabyte, day: today)
        var delivered = DeliveredMoments()
        delivered.record(warning.target, id: warning.requestIdentifier)
        delivered.record(limit.target, id: limit.requestIdentifier)
        var checking = input(.checkingNetwork)
        #expect(delivered.obsolete(in: checking, today: today).isEmpty)
        checking.configuration.addTopUp(.megabyte, plan: sample.planID, app: sample.xcode, day: today)
        #expect(delivered.obsolete(in: checking, today: today) == [limit.requestIdentifier])
        checking.enabled.remove(.eightyPercent)
        #expect(delivered.obsolete(in: checking, today: today) == [warning.requestIdentifier])

        var offline = input(.unreachable)
        delivered.record(limit.target, id: limit.requestIdentifier)
        #expect(delivered.obsolete(in: offline, today: calendarDay("2026-12-02")) == [limit.requestIdentifier])
        delivered.record(warning.target, id: warning.requestIdentifier)
        offline.configuration = .empty
        #expect(delivered.obsolete(in: offline, today: today) == [warning.requestIdentifier])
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
