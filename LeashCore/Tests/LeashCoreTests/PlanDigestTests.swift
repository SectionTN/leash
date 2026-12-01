import Foundation
import Testing

@testable import LeashCore

struct PlanDigestTests {
    let sample = SampleDay()

    @Test func theSampleDayAddsUp() throws {
        let digest = try #require(sample.digest())
        #expect(digest.used == 600 * .megabyte)
        #expect(digest.left == 400 * .megabyte)
        #expect(digest.leftThisMorning == 13 * .gigabyte)
        #expect(digest.periodUsed == 17_600 * .megabyte)
        #expect(digest.systemAndOther == 30 * .megabyte)
        #expect(digest.apps.map(\.app) == [sample.safari, sample.xcode, sample.mail, sample.node, sample.slack])
        #expect(
            digest.notices == [
                .newApp(sample.dropbox, triedAt: sample.at("14:31")),
                .limitReached(sample.xcode, limit: 200 * .megabyte, triedAt: sample.at("14:20")),
            ])
        #expect(!digest.isOver)
        #expect(!digest.countOnly)
        #expect(digest.topUp == 0)
        #expect(digest.allowance == .gigabyte)
    }

    @Test func eachLineCarriesItsRuleCutAndAttempt() throws {
        let digest = try #require(sample.digest())
        let xcode = try #require(digest.apps.first { $0.app == sample.xcode })
        #expect(xcode.today == 200 * .megabyte)
        #expect(xcode.rule == AppRule(state: .allowed, dailyLimit: 200 * .megabyte))
        #expect(xcode.cut == .appLimit)
        #expect(xcode.triedAt == sample.at("14:20"))
    }

    @Test func yesterdaysAttemptsAreNotNotices() throws {
        var snapshot = sample.snapshot
        snapshot.blockedAttempts[sample.dropbox] = day("2026-11-30 23:59", sample.utc)
        snapshot.blockedAttempts[sample.slack] = day("2026-11-30 23:59", sample.utc)
        let digest = try #require(sample.digest(snapshot))
        #expect(digest.notices.allSatisfy { if case .newApp = $0 { false } else { true } })
        #expect(!digest.apps.map(\.app).contains(sample.slack))
    }

    @Test func aTopUpRaisesTheLimitAndIsReported() throws {
        var configuration = sample.configuration
        configuration.topUps = [
            TopUp(planID: sample.planID, day: calendarDay("2026-12-01"), app: nil, bytes: .defaultTopUp)
        ]
        var snapshot = sample.snapshot
        snapshot.todayLimit = 1_200 * .megabyte
        let digest = try #require(sample.digest(snapshot, configuration))
        #expect(digest.limit == 1_200 * .megabyte)
        #expect(digest.topUp == 200 * .megabyte)
        #expect(digest.allowance == .gigabyte)
    }

    @Test func yesterdaysAndOneAppsTopUpsDoNotCount() throws {
        var configuration = sample.configuration
        configuration.topUps = [
            TopUp(planID: sample.planID, day: calendarDay("2026-11-30"), app: nil, bytes: .defaultTopUp),
            TopUp(planID: sample.planID, day: calendarDay("2026-12-01"), app: sample.xcode, bytes: .defaultTopUp),
        ]
        #expect(try #require(sample.digest(nil, configuration)).topUp == 0)
    }

    @Test func overTheLimitLeavesZero() throws {
        var snapshot = sample.snapshot
        snapshot.todayTotal = UsageTotals(bytesIn: 1_100 * .megabyte, bytesOut: 0)
        let digest = try #require(sample.digest(snapshot))
        #expect(digest.left == 0)
        #expect(digest.isOver)
    }

    @Test func noPlanMeansNoDigest() {
        var snapshot = sample.snapshot
        snapshot.planID = nil
        #expect(sample.digest(snapshot) == nil)
        var configuration = sample.configuration
        configuration.plans = []
        #expect(sample.digest(nil, configuration) == nil)
    }

    @Test func countOnlyIsReadFromTheConfiguration() throws {
        var configuration = sample.configuration
        configuration.pause = Pause(mode: .countOnly)
        #expect(try #require(sample.digest(nil, configuration)).countOnly)
    }

    @Test func countOnlyHasNoNewAppNotices() throws {
        var configuration = sample.configuration
        configuration.pause = Pause(mode: .countOnly)
        let digest = try #require(sample.digest(nil, configuration))
        #expect(digest.newAppCount == 0)
        #expect(digest.notices.allSatisfy { if case .newApp = $0 { false } else { true } })
    }

    @Test func newAppNoticesKeepANameOrderAsAppsRetry() throws {
        var configuration = sample.configuration
        configuration.rules[sample.planID]?[sample.safari] = nil
        var snapshot = sample.snapshot
        snapshot.blockedAttempts[sample.safari] = sample.at("14:35")
        let first = try #require(sample.digest(snapshot, configuration)).notices.prefix(2).map(\.app)
        snapshot.blockedAttempts[sample.dropbox] = sample.at("14:40")
        let second = try #require(sample.digest(snapshot, configuration)).notices.prefix(2).map(\.app)
        #expect(first == [sample.dropbox, sample.safari])
        #expect(second == first)
    }

    @Test func anAppResetToNewShowsOnlyAsANotice() throws {
        var configuration = sample.configuration
        configuration.rules[sample.planID]?[sample.safari] = nil
        var snapshot = sample.snapshot
        snapshot.blockedAttempts[sample.safari] = sample.at("14:35")
        let digest = try #require(sample.digest(snapshot, configuration))
        #expect(digest.notices.contains(.newApp(sample.safari, triedAt: sample.at("14:35"))))
        #expect(!digest.apps.map(\.app).contains(sample.safari))
    }

    @Test func anAppsTopUpRaisesItsLimitFigure() throws {
        var configuration = sample.configuration
        configuration.topUps = [
            TopUp(planID: sample.planID, day: calendarDay("2026-12-01"), app: sample.xcode, bytes: .defaultTopUp)
        ]
        let digest = try #require(sample.digest(nil, configuration))
        #expect(
            digest.notices.contains(.limitReached(sample.xcode, limit: 400 * .megabyte, triedAt: sample.at("14:20"))))
        #expect(digest.apps.first { $0.app == sample.xcode }?.limit == 400 * .megabyte)
    }
}
