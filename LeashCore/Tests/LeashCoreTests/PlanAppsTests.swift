import Foundation
import Testing

@testable import LeashCore

struct PlanAppsTests {
    let sample = SampleDay()
    let w = Wording(locale: Locale(identifier: "en_GB"), timeZone: TimeZone(identifier: "UTC")!)

    func apps(
        _ snapshot: FilterSnapshot? = nil, _ configuration: FilterConfiguration? = nil, leash: AppKey? = nil
    ) -> PlanApps {
        PlanApps(
            plan: sample.plan, configuration: configuration ?? sample.configuration,
            snapshot: snapshot ?? sample.snapshot, now: sample.now, calendar: sample.utc, leash: leash)
    }

    @Test func theSampleDayListsElevenApps() {
        let apps = apps()
        #expect(
            Set(apps.lines.map(\.app))
                == [sample.safari, sample.xcode, sample.mail, sample.node, sample.slack, sample.dropbox])
        #expect(apps.system.map(\.app) == [sample.dns, sample.trustd, sample.apsd, sample.timed, .other])
        #expect(apps.count(.all) == 11)
        #expect(apps.count(.needsYou) == 2)
        #expect(apps.count(.allowed) == 4)
        #expect(apps.count(.blocked) == 1)
        #expect(apps.lines.first { $0.app == sample.safari }?.today == 274 * .megabyte)
    }

    @Test func newAppShowsWhyItStoppedOnlyWhileWaiting() {
        #expect(apps().lines.first { $0.app == sample.dropbox }?.cut == .unknown)
        var configuration = sample.configuration
        configuration.newApps = .allowAndCount
        #expect(apps(nil, configuration).lines.first { $0.app == sample.dropbox }?.cut == nil)
    }

    @Test func needsYouMatchesThePopoversNotices() throws {
        let digest = try #require(sample.digest())
        #expect(apps().needsYou == Set(digest.notices.map(\.app)))
        var configuration = sample.configuration
        configuration.pause = Pause(mode: .countOnly)
        let countOnly = try #require(sample.digest(nil, configuration))
        #expect(apps(nil, configuration).needsYou == Set(countOnly.notices.map(\.app)))
    }

    @Test func allowAndCountNeedsNothingFromTheUser() throws {
        var configuration = sample.configuration
        configuration.newApps = .allowAndCount
        #expect(apps(nil, configuration).needsYou == [sample.xcode])
        let digest = try #require(sample.digest(nil, configuration))
        #expect(apps(nil, configuration).needsYou == Set(digest.notices.map(\.app)))
        var old = sample.snapshot
        old.serviceVersion = 1
        #expect(apps(old, configuration).needsYou == [sample.dropbox, sample.xcode])
    }

    @Test func anotherPlanShowsRulesWithoutUse() {
        var snapshot = sample.snapshot
        snapshot.planID = UUID()
        let apps = apps(snapshot)
        #expect(Set(apps.lines.map(\.app)) == [sample.safari, sample.xcode, sample.mail, sample.node, sample.slack])
        #expect(apps.lines.allSatisfy { $0.today == 0 && $0.triedAt == nil && $0.cut == nil })
        #expect(apps.needsYou.isEmpty)
        let offline = PlanApps(
            plan: sample.plan, configuration: sample.configuration, snapshot: nil, now: sample.now,
            calendar: sample.utc, leash: nil)
        #expect(offline.lines.count == 5)
    }

    @Test func yesterdaysAttemptsAreNotListed() {
        var snapshot = sample.snapshot
        let photos = AppKey.signed(team: "apple", identifier: "com.apple.Photos")
        snapshot.blockedAttempts[photos] = day("2026-11-30 23:50", sample.utc)
        let apps = apps(snapshot)
        #expect(!apps.lines.map(\.app).contains(photos))
        #expect(!apps.needsYou.contains(photos))
    }

    @Test func searchMatchesNameIdentifierAndDeveloper() {
        let apps = apps()
        let names: [AppKey: String] = [sample.safari: "Safari", sample.slack: "Slack", sample.dropbox: "Dropbox"]
        let developers: [AppKey: String] = [sample.dropbox: "Dropbox, Inc."]
        func found(_ text: String) -> Set<AppKey> {
            Set(
                apps.shown(.all, search: text, name: { names[$0] ?? $0.shortName }, developer: { developers[$0] })
                    .map(\.app))
        }
        #expect(found("saf") == [sample.safari])
        #expect(found("tinyspeck") == [sample.slack])
        #expect(found("Inc.") == [sample.dropbox])
        #expect(found("").count == 6)
        #expect(
            apps.shown(.blocked, search: "", name: \.shortName, developer: { _ in nil }).map(\.app) == [sample.slack])
    }

    @Test func equalUseKeepsOneOrder() {
        let keys: [AppKey] = (0..<6).map { .signed(team: "T\($0)", identifier: "same") }
        let lines = keys.map { AppLine(app: $0, today: .megabyte, rule: nil, limit: nil, cut: nil, triedAt: nil) }
        let once = sorted(lines, by: .today, ascending: false, name: { _ in "Same" }).map(\.app)
        let again = sorted(lines.reversed(), by: .today, ascending: false, name: { _ in "Same" }).map(\.app)
        #expect(once == again)
        let byUse = sorted(apps().lines, by: .today, ascending: false, name: \.shortName).map(\.app)
        #expect(byUse.prefix(2) == [sample.safari, sample.xcode])
    }

    @Test func theBasicsShowUnderAllAndFollowTheSearch() {
        let apps = apps()
        func system(_ filter: AppFilter, _ text: String) -> [AppKey] {
            apps.shownSystem(
                filter, search: text, name: { AppleBasics.plainName($0) ?? $0.shortName }, developer: { _ in nil }
            )
            .map(\.app)
        }
        #expect(system(.all, "") == [sample.dns, sample.trustd, sample.apsd, sample.timed, .other])
        #expect(system(.all, "certificate") == [sample.trustd])
        #expect(system(.all, "mdns") == [sample.dns])
        #expect(system(.all, "zoomm") == [])
        #expect(system(.alwaysAllowed, "") == [])
        #expect(system(.needsYou, "") == [])
    }

    @Test func aHeldOrderKeepsRowsInPlaceWhileTheirUseChanges() {
        let before = sorted(apps().lines, by: .today, ascending: false, name: \.shortName)
        var snapshot = sample.snapshot
        snapshot.apps = snapshot.apps.map { $0.app == sample.mail ? sample.line(sample.mail, 500) : $0 }
        let after = sorted(apps(snapshot).lines, by: .today, ascending: false, name: \.shortName)
        #expect(after.first?.app == sample.mail)
        let held = keepingOrder(before.map(\.app), after)
        #expect(held.map(\.app) == before.map(\.app))
        #expect(held.first { $0.app == sample.mail }?.today == 500 * .megabyte)
    }

    @Test func aHeldOrderDropsGoneAppsAndPutsNewOnesLast() {
        func line(_ app: AppKey, _ megabytes: Bytes) -> AppLine {
            AppLine(app: app, today: megabytes * .megabyte, rule: nil, limit: nil, cut: nil, triedAt: nil)
        }
        let photos = AppKey.signed(team: "apple", identifier: "com.apple.Photos")
        let music = AppKey.signed(team: "apple", identifier: "com.apple.Music")
        let now = [line(photos, 900), line(sample.xcode, 200), line(music, 80), line(sample.safari, 10)]
        let held = keepingOrder([sample.safari, sample.mail, sample.xcode], now)
        #expect(held.map(\.app) == [sample.safari, sample.xcode, photos, music])
        #expect(keepingOrder([], now) == now)
    }

    @Test func filterTitlesCountAllAndWhatNeedsYou() {
        let onPlan = apps()
        #expect(
            AppFilter.allCases.map { onPlan.title(of: $0) }
                == ["All 11", "Needs You 2", "Allowed", "Always Allowed", "Blocked"])
        var snapshot = sample.snapshot
        snapshot.planID = UUID()
        #expect(apps(snapshot).title(of: .needsYou) == "Needs You")
        #expect(apps(snapshot).title(of: .all) == "All 10")
    }

    @Test func footerReadsAppsAndToday() {
        #expect(apps().footer(w, counting: .packets) == "11 apps · 600 MB today")
        #expect(apps().footer(w, counting: .statistics) == "11 apps · 600 MB today · usage may be incomplete")
        #expect(apps().footer(w.forVoiceOver, counting: .statistics).contains("600 megabytes today"))
        var snapshot = sample.snapshot
        snapshot.planID = UUID()
        #expect(apps(snapshot).footer(w, counting: .packets) == "10 apps")
        #expect(apps(snapshot).footer(w, counting: .statistics) == "10 apps")
    }

    @Test func leashIsListedAlwaysAllowedAndNeverNeedsYou() {
        var snapshot = sample.snapshot
        snapshot.apps.append(sample.line(sample.leash, 3))
        snapshot.blockedAttempts[sample.leash] = sample.at("14:30")
        let apps = apps(snapshot, leash: sample.leash)
        let row = apps.lines.first { $0.app == sample.leash }
        #expect(row?.rule == AppRule(state: .essential))
        #expect(row?.cut == nil)
        #expect(!apps.needsYou.contains(sample.leash))
    }
}
