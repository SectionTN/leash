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
        #expect(digest.apps.map(\.app) == [sample.safari, sample.xcode, sample.mail, sample.node])
        #expect(digest.blocked.map(\.app) == [sample.slack])
        #expect(
            digest.notices == [
                .newApp(sample.dropbox, triedAt: sample.at("14:31")),
                .limitReached(sample.xcode, limit: 200 * .megabyte),
            ])
        #expect(!digest.isOver)
        #expect(!digest.countOnly)
        #expect(digest.topUp == 0)
        #expect(digest.allowance == .gigabyte)
    }

    @Test func allowAndCountListsNewAppsByUseWithoutNotices() throws {
        var configuration = sample.configuration
        configuration.newApps = .allowAndCount
        var snapshot = sample.snapshot
        snapshot.apps.append(sample.line(sample.dropbox, 30))
        let digest = try #require(sample.digest(snapshot, configuration))
        #expect(digest.newAppCount == 0)
        #expect(digest.apps.map(\.app).contains(sample.dropbox))
        #expect(digest.notices.map(\.app) == [sample.xcode])
        #expect(!digest.countOnly)
    }

    @Test func anOldExtensionKeepsNewAppsWaiting() throws {
        var configuration = sample.configuration
        configuration.newApps = .allowAndCount
        var snapshot = sample.snapshot
        snapshot.serviceVersion = 1
        snapshot.apps.append(sample.line(sample.dropbox, 30))
        let digest = try #require(sample.digest(snapshot, configuration))
        #expect(digest.newAppCount == 1)
        #expect(!digest.apps.map(\.app).contains(sample.dropbox))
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

    @Test func theBlockedGroupShowsTheNewestThreeAndCountsTheRest() throws {
        var configuration = sample.configuration
        var snapshot = sample.snapshot
        let extra = (1...4).map { AppKey.signed(team: "T", identifier: "com.example.app\($0)") }
        for (index, app) in extra.enumerated() {
            configuration.rules[sample.planID]?[app] = AppRule(state: .blocked)
            snapshot.blockedAttempts[app] = sample.at("14:1\(index)")
        }
        let digest = try #require(sample.digest(snapshot, configuration))
        #expect(digest.blocked.map(\.app) == [extra[3], extra[2], extra[1]])
        #expect(digest.moreBlocked == 2)
        #expect(digest.apps.allSatisfy { $0.rule?.state != .blocked || $0.today > 0 })
    }

    @Test func countOnlyListsAppsWithNoRuleThatUsedData() throws {
        var configuration = sample.configuration
        configuration.pause = Pause(mode: .countOnly)
        var snapshot = sample.snapshot
        snapshot.apps.append(sample.line(sample.dropbox, 300))
        let digest = try #require(sample.digest(snapshot, configuration))
        #expect(digest.apps.first?.app == sample.dropbox)
        #expect(digest.apps.first?.rule == nil)
    }

    @Test func noticesFollowTheNamesShown() throws {
        var configuration = sample.configuration
        configuration.rules[sample.planID]?[sample.safari] = nil
        var snapshot = sample.snapshot
        snapshot.blockedAttempts[sample.safari] = sample.at("14:35")
        let names: [AppKey: String] = [sample.dropbox: "Zip Drop", sample.safari: "Browser"]
        let digest = try #require(
            PlanDigest(
                snapshot: snapshot, configuration: configuration, now: sample.now, calendar: sample.utc, leash: nil,
                name: { names[$0] ?? $0.shortName }))
        #expect(digest.notices.prefix(2).map(\.app) == [sample.safari, sample.dropbox])
    }

    @Test func noticesWithTheSameNameKeepOneOrder() throws {
        let keys: [AppKey] = (0..<6).map { .signed(team: "T\($0)", identifier: "node") }
        var snapshot = sample.snapshot
        for key in keys { snapshot.blockedAttempts[key] = sample.at("14:30") }
        let expected = keys.sorted { String(describing: $0) < String(describing: $1) }
        let digest = try #require(
            PlanDigest(
                snapshot: snapshot, configuration: sample.configuration, now: sample.now, calendar: sample.utc,
                leash: nil,
                name: { _ in "Node" }))
        #expect(digest.notices.map(\.app).filter(keys.contains) == expected)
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
            digest.notices.contains(.limitReached(sample.xcode, limit: 400 * .megabyte)))
        #expect(digest.apps.first { $0.app == sample.xcode }?.limit == 400 * .megabyte)
    }

    @Test func eachNameIsReadOncePerDigest() throws {
        let keys: [AppKey] = (0..<6).map { .signed(team: "T", identifier: "com.example.app\($0)") }
        var snapshot = sample.snapshot
        for key in keys { snapshot.blockedAttempts[key] = sample.at("14:30") }
        var reads: [AppKey: Int] = [:]
        _ = try #require(
            PlanDigest(
                snapshot: snapshot, configuration: sample.configuration, now: sample.now, calendar: sample.utc,
                leash: nil,
                name: {
                    reads[$0, default: 0] += 1
                    return $0.shortName
                }))
        #expect(!reads.isEmpty)
        #expect(reads.values.allSatisfy { $0 == 1 })
    }

    @Test func aBlockedAppAmongTheBusiestIsListedOnce() throws {
        var configuration = sample.configuration
        var snapshot = sample.snapshot
        let app = AppKey.signed(team: "T", identifier: "com.example.busy")
        configuration.rules[sample.planID]?[app] = AppRule(state: .blocked)
        snapshot.apps.append(sample.line(app, 900))
        snapshot.blockedAttempts[app] = sample.at("14:10")
        let digest = try #require(sample.digest(snapshot, configuration))
        #expect(digest.apps.contains { $0.app == app })
        #expect(!digest.blocked.contains { $0.app == app })
    }

    @Test func exactlyThreeBlockedAppsLeaveNoRest() throws {
        var configuration = sample.configuration
        var snapshot = sample.snapshot
        let extra = (1...2).map { AppKey.signed(team: "T", identifier: "com.example.app\($0)") }
        for (index, app) in extra.enumerated() {
            configuration.rules[sample.planID]?[app] = AppRule(state: .blocked)
            snapshot.blockedAttempts[app] = sample.at("14:1\(index)")
        }
        let digest = try #require(sample.digest(snapshot, configuration))
        #expect(digest.blocked.count == 3)
        #expect(digest.moreBlocked == 0)
    }

    @Test func leashIsNeverNewHere() throws {
        var snapshot = sample.snapshot
        snapshot.apps.append(sample.line(sample.leash, 300))
        snapshot.blockedAttempts[sample.leash] = sample.at("14:30")
        let digest = try #require(sample.digest(snapshot, leash: sample.leash))
        #expect(!digest.notices.map(\.app).contains(sample.leash))
        #expect(digest.apps.first { $0.app == sample.leash }?.rule == AppRule(state: .essential))
    }

    @Test func leashIsNeverANewAppUsingData() throws {
        var configuration = sample.configuration
        configuration.newApps = .allowAndCount
        var snapshot = sample.snapshot
        snapshot.apps.append(sample.line(sample.leash, 30))
        #expect(try #require(sample.digest(snapshot, configuration)).newAppsUsingData == 1)
        #expect(try #require(sample.digest(snapshot, configuration, leash: sample.leash)).newAppsUsingData == 0)
    }
}
