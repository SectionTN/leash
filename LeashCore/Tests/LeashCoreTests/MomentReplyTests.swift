import Foundation
import Testing

@testable import LeashCore

struct MomentReplyTests {
    let sample = SampleDay()
    let today = calendarDay("2026-12-01")

    func reply(_ button: MomentButton?, _ target: MomentTarget, plans: [Plan]? = nil) -> MomentReply {
        var configuration = sample.configuration
        if let plans { configuration.plans = plans }
        return MomentReply.answering(button, target: target, configuration: configuration, today: today)
    }

    func target(_ kind: MomentKind, app: AppKey? = nil) -> MomentTarget {
        MomentTarget(kind: kind, plan: kind == .hotspot || kind == .stopped ? nil : sample.planID, app: app, day: today)
    }

    @Test func allowWritesTheRuleOnlyOnAPlanThatStillExists() {
        let target = MomentTarget(kind: .newApps, plan: sample.planID, app: sample.dropbox, day: today)
        #expect(reply(.allow, target) == .setState(.allowed, app: sample.dropbox, plan: sample.planID))
        #expect(reply(.keepBlocked, target) == .setState(.blocked, app: sample.dropbox, plan: sample.planID))
        #expect(reply(.allow, target, plans: []) == .nothing)
        #expect(reply(.keepBlocked, target, plans: []) == .nothing)
    }

    @Test func aLateAllowOpensTheOriginalPlanWithoutChangingAnyRule() {
        var notification = target(.newApps, app: sample.dropbox)
        notification.day = calendarDay("2026-11-30")
        #expect(reply(.allow, notification) == .openApps(plan: sample.planID, filter: .all))
        #expect(reply(.keepBlocked, notification) == .nothing)
        #expect(reply(.allow, notification, plans: []) == .nothing)
        notification.app = sample.slack
        #expect(reply(.allow, notification) == .nothing)
        notification.app = nil
        #expect(reply(.allow, notification) == .nothing)
        notification.app = sample.dropbox
        notification.day = nil
        #expect(reply(.allow, notification) == .setState(.allowed, app: sample.dropbox, plan: sample.planID))
    }

    @Test func anOldNotificationDoesNotReplaceAChoice() {
        let original = target(.newApps, app: sample.slack)
        #expect(reply(.allow, original) == .nothing)
        #expect(reply(.keepBlocked, target(.newApps, app: sample.safari)) == .nothing)
    }

    @Test func anAppTopUpRequiresTheSameLimit() {
        for app in [sample.xcode, sample.safari, sample.slack, sample.dropbox] {
            let notification = Moment.appLimit(plan: sample.planID, app: app, limit: 50 * .megabyte, day: today)
            #expect(reply(.addData, notification.target) == .openPopover)
        }
    }

    @Test func anAppTopUpAccountsForEarlierTopUpsAndANewBlock() {
        let limit = Moment.appLimit(plan: sample.planID, app: sample.xcode, limit: 250 * .megabyte, day: today).target
        var config = sample.configuration
        config.topUps = [TopUp(planID: sample.planID, day: today, app: sample.xcode, bytes: 50 * .megabyte)]
        let reply = MomentReply.answering(.addData, target: limit, configuration: config, today: today)
        #expect(reply == .addData(plan: sample.planID, app: sample.xcode))
        config.rules[sample.planID]?[sample.xcode] = AppRule(state: .blocked, dailyLimit: 200 * .megabyte)
        #expect(MomentReply.answering(.addData, target: limit, configuration: config, today: today) == .openPopover)
    }

    @Test func addDataOnALaterDayOpensThePopover() {
        let limit = Moment.appLimit(plan: sample.planID, app: sample.xcode, limit: 200 * .megabyte, day: today).target
        #expect(reply(.addData, limit) == .addData(plan: sample.planID, app: sample.xcode))
        #expect(
            MomentReply.answering(
                .addData, target: limit, configuration: sample.configuration, today: calendarDay("2026-12-02"))
                == .openPopover)
        #expect(reply(.addData, target(.usedUp)) == .addData(plan: sample.planID, app: nil))
        #expect(reply(.addData, target(.usedUp), plans: []) == .openPopover)
    }

    @Test func anActionForAnotherKindCannotChangeAPlan() {
        #expect(reply(.allow, target(.appLimit, app: sample.xcode)) == .nothing)
        #expect(reply(.addData, target(.newApps, app: sample.dropbox)) == .nothing)
    }

    @Test func aClickOpensWhereTheFixIs() {
        for kind in [MomentKind.eightyPercent, .usedUp, .appLimit, .stopped] {
            #expect(reply(nil, target(kind)) == .openPopover)
        }
        #expect(reply(nil, target(.newApps, app: sample.dropbox)) == .openApps(plan: sample.planID, filter: .needsYou))
        #expect(reply(nil, target(.renewed)) == .openApps(plan: sample.planID, filter: .all))
        #expect(reply(nil, Moment.hotspot(sample.network).target) == .openAddPlan(sample.network))
        #expect(reply(nil, target(.hotspot)) == .openPopover)
    }

    @Test func reviewFollowsTheMacWhenThePlanIsGone() {
        #expect(reply(.review, target(.newApps)) == .openApps(plan: sample.planID, filter: .needsYou))
        #expect(reply(.review, target(.newApps), plans: []) == .openApps(plan: nil, filter: .needsYou))
        #expect(reply(nil, target(.renewed), plans: []) == .openApps(plan: nil, filter: .all))
    }

    @Test func theOtherButtonsOpenLeashOrLeaveItAlone() {
        #expect(reply(.openLeash, target(.usedUp)) == .openApps(plan: nil, filter: .all))
        #expect(reply(.openLeash, target(.stopped)) == .openApps(plan: nil, filter: .all))
        #expect(reply(.addPlan, Moment.hotspot(sample.network).target) == .openAddPlan(sample.network))
        #expect(reply(.addPlan, target(.hotspot)) == .openPopover)
        #expect(reply(.addPlan, target(.appLimit)) == .nothing)
        #expect(reply(.noPlan, target(.hotspot)) == .nothing)
    }
}
