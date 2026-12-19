import Foundation
import Testing

@testable import LeashCore

struct MomentTrackerTests {
    let sample = SampleDay()
    let figma = AppKey.signed(team: "T8M4L7Q2ZB", identifier: "com.figma.Desktop")
    let zoom = AppKey.signed(team: "BJ4HAAB9B3", identifier: "us.zoom.xos")
    var start: Date { sample.at("14:36") }
    var firstOfDecember: CalendarDay { calendarDay("2026-12-01") }

    /// The plan on `date` at `megabytes` used, with no app stopped but `cuts` and only the given attempts.
    /// `reportedOn` is the day the extension's figures are for, when it hasn't caught up with `date`.
    func status(
        _ megabytes: Bytes, topUp: Bytes = 0, attempts: [AppKey: Date] = [:], cuts: [AppKey: DropReason] = [:],
        on date: Date? = nil, reportedOn: Date? = nil, usedBeforeToday: Bytes = 17 * .gigabyte,
        configuration: FilterConfiguration? = nil
    ) -> LeashStatus {
        let date = date ?? sample.now
        let configuration = configuration ?? sample.configuration
        var snapshot = sample.snapshot
        snapshot.todayTotal = UsageTotals(bytesIn: megabytes * .megabyte, bytesOut: 0)
        snapshot.todayLimit = .gigabyte + topUp * .megabyte
        snapshot.blockedAttempts = attempts
        snapshot.apps = snapshot.apps.map {
            AppSnapshot(app: $0.app, today: $0.today, rule: $0.rule, cut: cuts[$0.app])
        }
        snapshot.period = period(of: configuration.plans[0], on: reportedOn ?? date, usedBeforeToday: usedBeforeToday)
        return .onPlan(
            PlanDigest(snapshot: snapshot, configuration: configuration, now: date, calendar: sample.utc, leash: nil)!)
    }

    /// The period the extension reports for `plan` on `date`.
    func period(of plan: Plan, on date: Date, usedBeforeToday: Bytes) -> PeriodSnapshot {
        let span = plan.period(containing: date, calendar: sample.utc)
        return PeriodSnapshot(
            start: CalendarDay(span.start, calendar: sample.utc), end: CalendarDay(span.end, calendar: sample.utc),
            daysLeft: plan.daysLeft(on: date, calendar: sample.utc), countedBeforeToday: usedBeforeToday,
            usedBeforeToday: usedBeforeToday)
    }

    func update(
        _ tracker: inout MomentTracker, _ status: LeashStatus, at date: Date, visible: Bool = false,
        byLeash: Bool = false, expensive: Bool = false, enabled: Set<MomentKind> = Set(MomentKind.allCases),
        configuration: FilterConfiguration? = nil
    ) -> [Moment] {
        let input = MomentInput(
            status: status, configuration: configuration ?? sample.configuration, isExpensive: expensive,
            turnedOffByLeash: byLeash, surfaceVisible: visible, enabled: enabled)
        return tracker.update(input, now: date, calendar: sample.utc)
    }

    @Test func eightyPercentWaitsAMinuteThenGoesOutOnce() {
        var tracker = MomentTracker()
        #expect(update(&tracker, status(800), at: start).isEmpty)
        #expect(update(&tracker, status(820), at: start + 30).isEmpty)
        #expect(
            update(&tracker, status(830), at: start + 65) == [
                .eightyPercent(
                    plan: sample.planID, planName: "iPhone hotspot", left: 170 * .megabyte, day: firstOfDecember)
            ])
        #expect(update(&tracker, status(900), at: start + 600).isEmpty)
    }

    @Test func usedUpInsideTheMinuteTakesTheEightyPercentsPlace() {
        var tracker = MomentTracker()
        _ = update(&tracker, status(800), at: start)
        #expect(
            update(&tracker, status(1_000), at: start + 20) == [
                .usedUp(plan: sample.planID, planName: "iPhone hotspot", day: firstOfDecember)
            ])
        #expect(update(&tracker, status(1_000), at: start + 120).isEmpty)
    }

    @Test func usedUpGoesOutOnceAndOnceMoreWhenAddedDataRunsOut() {
        var tracker = MomentTracker()
        #expect(update(&tracker, status(1_000), at: start).map(\.kind) == [.usedUp])
        #expect(update(&tracker, status(1_050, topUp: 200), at: start + 5).isEmpty)
        #expect(update(&tracker, status(1_200, topUp: 200), at: start + 10).map(\.kind) == [.usedUp])
        #expect(update(&tracker, status(1_400, topUp: 400), at: start + 15).isEmpty)
    }

    @Test func theFirstNewAppGoesOutAtOnceThenOneSummary() {
        var tracker = MomentTracker()
        let first = update(&tracker, status(100, attempts: [sample.dropbox: start]), at: start)
        #expect(first == [.newApp(plan: sample.planID, planName: "iPhone hotspot", app: sample.dropbox)])
        let more: [AppKey: Date] = [sample.dropbox: start, figma: start + 60, zoom: start + 120]
        #expect(update(&tracker, status(100, attempts: more), at: start + 130).isEmpty)
        let summary = update(&tracker, status(100, attempts: more), at: start + 601)
        #expect(summary == [.newApps(plan: sample.planID, planName: "iPhone hotspot", apps: [zoom, figma])])
        #expect(update(&tracker, status(100, attempts: more), at: start + 1_300).isEmpty)
    }

    @Test func anAppIsNamedOnceUntilItsRuleChanges() {
        var ignored = MomentTracker()
        _ = update(&ignored, status(100, attempts: [sample.dropbox: start]), at: start)
        #expect(update(&ignored, status(100, attempts: [sample.dropbox: start + 900]), at: start + 900).isEmpty)

        var tracker = MomentTracker()
        _ = update(&tracker, status(100, attempts: [sample.dropbox: start]), at: start)
        var allowed = sample.configuration
        allowed.rules[sample.planID]?[sample.dropbox] = AppRule(state: .allowed)
        _ = update(&tracker, status(100, configuration: allowed), at: start + 60, configuration: allowed)
        // Asked again: the rule is gone and Dropbox tries once more.
        #expect(
            update(&tracker, status(100, attempts: [sample.dropbox: start + 900]), at: start + 900) == [
                .newApp(plan: sample.planID, planName: "iPhone hotspot", app: sample.dropbox)
            ])
    }

    @Test func nothingIsSentWhileTheScreenSaysIt() {
        var tracker = MomentTracker()
        #expect(update(&tracker, status(1_000), at: start, visible: true).isEmpty)
        #expect(update(&tracker, status(1_000), at: start + 5).isEmpty)
    }

    @Test func closingAWindowDoesNotSendWhatWasAlreadyVisible() {
        var tracker = MomentTracker()
        _ = update(&tracker, status(100, attempts: [sample.dropbox: start]), at: start)
        let next = status(810, attempts: [figma: start + 10])
        _ = update(&tracker, next, at: start + 10, visible: true)
        #expect(update(&tracker, next, at: start + 80).isEmpty)
        #expect(update(&tracker, next, at: start + 610).isEmpty)
    }

    @Test func allowAndCountCancelsTheBlockedAppsWaitingForASummary() {
        var tracker = MomentTracker()
        _ = update(&tracker, status(100, attempts: [sample.dropbox: start]), at: start)
        let attempts = [figma: start + 10]
        _ = update(&tracker, status(100, attempts: attempts), at: start + 10)
        var allowed = sample.configuration
        allowed.newApps = .allowAndCount
        let next = status(100, attempts: attempts, configuration: allowed)
        #expect(update(&tracker, next, at: start + 620, configuration: allowed).isEmpty)
    }

    @Test func anAppWaitingAtMidnightIsNotAnnouncedTheNextDay() {
        var tracker = MomentTracker()
        let late = day("2026-12-01 23:58", sample.utc)
        _ = update(&tracker, status(100, attempts: [sample.dropbox: late], on: late), at: late)
        _ = update(&tracker, status(100, attempts: [figma: late + 1], on: late), at: late + 2)
        #expect(update(&tracker, status(100, on: late + 610), at: late + 610).isEmpty)
    }

    @Test func loadingAfterSleepRestartsTheMinuteBeforeAStopAlert() {
        var tracker = MomentTracker()
        _ = update(&tracker, status(100), at: start)
        _ = update(&tracker, .unreachable, at: start + 5)
        _ = update(&tracker, .loading, at: start + 120)
        for seconds in stride(from: 125, through: 185, by: 10) {
            #expect(update(&tracker, .unreachable, at: start + Double(seconds)).isEmpty)
        }
        #expect(update(&tracker, .unreachable, at: start + 190) == [.stopped(.notResponding)])
    }

    @Test func theSameAppCanNeedPermissionOnTwoPlansInTheSameSecond() {
        var tracker = MomentTracker()
        var configuration = sample.configuration
        let second = Plan(name: "Office", size: .gigabyte, periodDays: 30, startDay: sample.plan.startDay)
        configuration.plans.append(second)
        let first = status(100, attempts: [figma: start])
        _ = update(&tracker, first, at: start, configuration: configuration)
        guard case .onPlan(var digest) = first else {
            Issue.record("Missing plan")
            return
        }
        digest.plan = second
        #expect(
            update(&tracker, .onPlan(digest), at: start, configuration: configuration) == [
                .newApp(plan: second.id, planName: second.name, app: figma)
            ])
    }

    @Test func aStopLeashWatchedGoesOutAfterAMinute() {
        var tracker = MomentTracker()
        _ = update(&tracker, status(100), at: start)
        for second in stride(from: 5, through: 60, by: 5) {
            #expect(update(&tracker, .unreachable, at: start + Double(second)).isEmpty)
        }
        #expect(update(&tracker, .unreachable, at: start + 66) == [.stopped(.notResponding)])
        #expect(update(&tracker, .unreachable, at: start + 71).isEmpty)
    }

    @Test func eachStopAfterLeashRanAgainIsToldOnce() {
        var tracker = MomentTracker()
        _ = update(&tracker, status(100), at: start)
        _ = update(&tracker, .unreachable, at: start + 5)
        #expect(update(&tracker, .unreachable, at: start + 30).isEmpty)
        // Still reconnecting: neither a stop nor Leash running.
        #expect(update(&tracker, .loading, at: start + 50).isEmpty)
        #expect(update(&tracker, .unreachable, at: start + 66) == [.stopped(.notResponding)])
        _ = update(&tracker, status(100), at: start + 70)
        for second in stride(from: 75, through: 135, by: 5) {
            #expect(update(&tracker, .filterOff, at: start + Double(second)).isEmpty)
        }
        #expect(update(&tracker, .setupNeeded, at: start + 140) == [.stopped(.off)])
    }

    @Test func aStopFoundAtLaunchIsNeverTold() {
        var tracker = MomentTracker()
        _ = update(&tracker, .loading, at: start)
        for second in stride(from: 5, through: 300, by: 5) {
            #expect(update(&tracker, .filterOff, at: start + Double(second)).isEmpty)
        }
    }

    @Test func aRelaunchRepeatsNothingAndWatchedNothing() throws {
        var tracker = MomentTracker()
        _ = update(&tracker, status(1_000), at: start)
        var relaunched = try JSONDecoder.leash.decode(
            MomentTracker.self, from: JSONEncoder.leash.encode(tracker))
        // Found off at launch: never a stop Leash watched.
        for second in stride(from: 5, through: 300, by: 5) {
            #expect(update(&relaunched, .filterOff, at: start + Double(second)).isEmpty)
        }
        #expect(update(&relaunched, status(1_000), at: start + 305).isEmpty)
    }

    @Test func aBlockedAppNeverNotifies() {
        var tracker = MomentTracker()
        #expect(update(&tracker, status(100, attempts: [sample.slack: start]), at: start).isEmpty)
        #expect(update(&tracker, status(100, attempts: [sample.slack: start + 600]), at: start + 600).isEmpty)
    }

    @Test func anAppAtItsLimitOncePerDay() {
        var tracker = MomentTracker()
        let cut: [AppKey: DropReason] = [sample.xcode: .appLimit]
        #expect(
            update(&tracker, status(600, cuts: cut), at: start) == [
                .appLimit(plan: sample.planID, app: sample.xcode, limit: 200 * .megabyte, day: firstOfDecember)
            ])
        #expect(update(&tracker, status(600, cuts: cut), at: start + 300).isEmpty)
        let nextDay = day("2026-12-02 10:00", sample.utc)
        #expect(
            update(&tracker, status(600, cuts: cut, on: nextDay), at: nextDay) == [
                .appLimit(
                    plan: sample.planID, app: sample.xcode, limit: 200 * .megabyte, day: calendarDay("2026-12-02"))
            ])
    }

    @Test func aPlanRenewsOnTheFirstSnapshotOfANewPeriod() {
        var tracker = MomentTracker()
        #expect(update(&tracker, status(100), at: start).isEmpty)
        let renewal = day("2026-12-14 08:00", sample.utc)
        let renewed = status(0, on: renewal, usedBeforeToday: 0)
        #expect(
            update(&tracker, renewed, at: renewal) == [
                .renewed(
                    plan: sample.planID, planName: "iPhone hotspot", left: 30 * .gigabyte, days: 30,
                    perDay: .gigabyte)
            ])
        #expect(update(&tracker, renewed, at: renewal + 60).isEmpty)
        var firstSight = MomentTracker()
        #expect(update(&firstSight, renewed, at: renewal).isEmpty)
    }

    @Test func aDailyPlanRenewsQuietly() {
        let daily = Plan(
            id: sample.planID, name: "Day pass", size: .gigabyte, periodDays: 1, startDay: firstOfDecember,
            networks: [sample.network])
        var configuration = sample.configuration
        configuration.plans = [daily]
        var tracker = MomentTracker()
        let first = status(100, usedBeforeToday: 0, configuration: configuration)
        _ = update(&tracker, first, at: start, configuration: configuration)
        let nextDay = day("2026-12-02 08:00", sample.utc)
        let next = status(0, on: nextDay, usedBeforeToday: 0, configuration: configuration)
        #expect(update(&tracker, next, at: nextDay, configuration: configuration).isEmpty)
    }

    @Test func theHotspotHintOncePerNetworkEver() {
        var tracker = MomentTracker()
        #expect(update(&tracker, .notPlan(sample.network), at: start, expensive: true) == [.hotspot(sample.network)])
        #expect(update(&tracker, .notPlan(sample.network), at: start + 86_400, expensive: true).isEmpty)
        let cafe = NetworkID(interfaceType: .wifi, gatewayMACBytes: [0x02, 0, 0, 0, 0, 0x01])!
        #expect(update(&tracker, .notPlan(cafe), at: start).isEmpty)
        #expect(update(&tracker, status(100), at: start, expensive: true).isEmpty)
    }

    @Test func aStopLeashMadeOrSleptThroughSendsNothing() {
        var turnedOff = MomentTracker()
        _ = update(&turnedOff, status(100), at: start)
        for second in stride(from: 5, through: 120, by: 5) {
            #expect(update(&turnedOff, .filterOff, at: start + Double(second), byLeash: true).isEmpty)
        }

        var slept = MomentTracker()
        _ = update(&slept, status(100), at: start)
        #expect(update(&slept, .unreachable, at: start + 5).isEmpty)
        let woke = start + 3_605
        for second in stride(from: 0, through: 60, by: 5) {
            #expect(update(&slept, .unreachable, at: woke + Double(second)).isEmpty)
        }
        #expect(update(&slept, .unreachable, at: woke + 65) == [.stopped(.notResponding)])
    }

    @Test func aSwitchThatIsOffDropsItsMomentForGood() {
        var tracker = MomentTracker()
        let withoutUsedUp = Set(MomentKind.allCases).subtracting([.usedUp])
        #expect(update(&tracker, status(1_000), at: start, enabled: withoutUsedUp).isEmpty)
        #expect(update(&tracker, status(1_000), at: start + 5).isEmpty)
    }

    @Test func midnightStartsANewDay() {
        var tracker = MomentTracker()
        let late = day("2026-12-01 23:59", sample.utc)
        let early = day("2026-12-02 00:01", sample.utc)
        #expect(update(&tracker, status(1_000, on: late), at: late).map(\.kind) == [.usedUp])
        #expect(
            update(&tracker, status(1_000, on: early), at: early) == [
                .usedUp(plan: sample.planID, planName: "iPhone hotspot", day: calendarDay("2026-12-02"))
            ])

        var eighty = MomentTracker()
        _ = update(&eighty, status(800, on: late - 60), at: late - 60)
        #expect(update(&eighty, status(800, on: late), at: late).map(\.kind) == [.eightyPercent])
        _ = update(&eighty, status(800, on: early), at: early)
        #expect(update(&eighty, status(800, on: early + 60), at: early + 60).map(\.kind) == [.eightyPercent])
    }

    @Test func figuresTheExtensionHasNotMovedToTodayTellNothing() {
        var tracker = MomentTracker()
        let midnight = day("2026-12-02 00:00", sample.utc) + 1
        let yesterday = day("2026-12-01 23:59", sample.utc)
        let cut: [AppKey: DropReason] = [sample.xcode: .appLimit]
        #expect(update(&tracker, status(1_000, cuts: cut, on: midnight, reportedOn: yesterday), at: midnight).isEmpty)
        let evening = day("2026-12-02 18:00", sample.utc)
        #expect(
            update(&tracker, status(1_000, cuts: cut, on: evening), at: evening).map(\.kind) == [.usedUp, .appLimit])
    }

    @Test func countOnlySendsNoUsedUpAndNoNewApps() {
        var counting = sample.configuration
        counting.pause = Pause(mode: .countOnly)
        var tracker = MomentTracker()
        let over = status(
            1_000, attempts: [sample.dropbox: start], cuts: [sample.xcode: .appLimit], configuration: counting)
        #expect(update(&tracker, over, at: start, configuration: counting).isEmpty)
        #expect(update(&tracker, over, at: start + 600, configuration: counting).isEmpty)
        // Blocking again while over: apps are stopped now.
        #expect(update(&tracker, status(1_000), at: start + 700).map(\.kind) == [.usedUp])

        var nearly = MomentTracker()
        _ = update(&nearly, status(800, configuration: counting), at: start, configuration: counting)
        #expect(
            update(&nearly, status(800, configuration: counting), at: start + 60, configuration: counting)
                .map(\.kind) == [.eightyPercent])
    }

    @Test func recordsForOldDaysAndRemovedPlansAreDropped() {
        var tracker = MomentTracker()
        func days() -> Set<CalendarDay>? { tracker.plans[sample.planID].map { Set($0.days.keys) } }
        _ = update(&tracker, status(1_000), at: start)
        let second = day("2026-12-02 10:00", sample.utc)
        _ = update(&tracker, status(100, on: second), at: second)
        #expect(days() == [firstOfDecember, calendarDay("2026-12-02")])
        let third = day("2026-12-03 10:00", sample.utc)
        _ = update(&tracker, status(100, on: third), at: third)
        #expect(days() == [calendarDay("2026-12-02"), calendarDay("2026-12-03")])

        var removed = sample.configuration
        removed.plans = []
        removed.rules = [:]
        _ = update(&tracker, .notPlan(sample.network), at: third + 5, configuration: removed)
        #expect(tracker.plans.isEmpty)
    }

    @Test func theSavedStateRoundTripsThroughJSON() throws {
        var tracker = MomentTracker()
        _ = update(&tracker, status(1_000), at: start)
        _ = update(&tracker, status(100, attempts: [sample.dropbox: start]), at: start + 5)
        _ = update(&tracker, status(100, attempts: [sample.dropbox: start, figma: start + 8]), at: start + 10)
        _ = update(&tracker, .notPlan(sample.network), at: start + 15, expensive: true)
        let decoded = try JSONDecoder.leash.decode(MomentTracker.self, from: JSONEncoder.leash.encode(tracker))
        #expect(decoded == tracker)
        #expect(decoded.plans[sample.planID]?.newApps.waiting == [figma])
    }

    @Test func aDamagedSavedStateFallsBackToAFreshOne() throws {
        #expect(MomentTracker(restoring: nil) == MomentTracker())
        #expect(MomentTracker(restoring: Data("not json".utf8)) == MomentTracker())
        #expect(MomentTracker(restoring: Data("[1, 2]".utf8)) == MomentTracker())

        var tracker = MomentTracker()
        _ = update(&tracker, status(1_000), at: start)
        _ = update(&tracker, .notPlan(sample.network), at: start + 5, expensive: true)
        let encoded = try JSONEncoder.leash.encode(tracker)
        var object = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        object["plans"] = "damaged"
        var restored = MomentTracker(restoring: try JSONSerialization.data(withJSONObject: object))
        // The networks already asked about survive a damaged plan record.
        #expect(update(&restored, .notPlan(sample.network), at: start + 10, expensive: true).isEmpty)
    }

    @Test func stopCausesFollowTheStatus() {
        #expect(StopCause(.filterOff) == .off)
        #expect(StopCause(.setupNeeded) == .off)
        #expect(StopCause(.unreachable) == .notResponding)
        #expect(StopCause(.loading) == nil)
        #expect(StopCause(status(100)) == nil)
    }

    @Test func onlyARenewalIsOffByDefault() {
        #expect(MomentKind.allCases.filter { !$0.isOnByDefault } == [.renewed])
    }
}
