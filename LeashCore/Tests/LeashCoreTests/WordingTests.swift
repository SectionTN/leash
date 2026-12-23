import Foundation
import Testing

@testable import LeashCore

struct WordingTests {
    let sample = SampleDay()
    let w = Wording(locale: Locale(identifier: "en_GB"), timeZone: TimeZone(identifier: "UTC")!)

    @Test func statesHavePlainTitles() {
        #expect(AppState.allowed.title == "Allowed")
        #expect(AppState.essential.title == "Always Allowed")
        #expect(AppState.blocked.title == "Blocked")
        #expect(AppState.essential.rawValue == "essential")
    }

    @Test func unitsNoteGroupsTheFigureForTheLocale() {
        #expect(w.unitsNote == "Leash counts like your carrier does: 1 GB is 1,000 MB.")
        let french = Wording(locale: Locale(identifier: "fr_FR"), timeZone: TimeZone(identifier: "UTC")!)
        #expect(french.unitsNote == "Leash counts like your carrier does: 1 GB is 1\u{202F}000 MB.")
    }

    @Test func daysShowInTheUserCalendar() {
        let utc = TimeZone(identifier: "UTC")!
        let hijri = Wording(locale: Locale(identifier: "en_US@calendar=islamic-umalqura"), timeZone: utc)
        let day = CalendarDay(year: 2026, month: 12, day: 2)
        var islamic = Calendar(identifier: .islamicUmmAlQura)
        islamic.timeZone = utc
        let midnight = Date(timeIntervalSince1970: 1_796_169_600)
        let expected = midnight.formatted(
            Date.FormatStyle(locale: hijri.locale, calendar: islamic, timeZone: utc).day().month(.abbreviated))
        #expect(hijri.day(day) == expected)
        #expect(hijri.day(day) != "Dec 2")
    }

    @Test func headerLine() throws {
        #expect(try #require(sample.digest()).headerLine(w) == "Wi\u{2011}Fi · renews 14 Dec")
        var configuration = sample.configuration
        configuration.pause = Pause(mode: .countOnly)
        // The count-only box says it, so the header stays the same.
        #expect(try #require(sample.digest(nil, configuration)).headerLine(w) == "Wi\u{2011}Fi · renews 14 Dec")
    }

    @Test func aPauseSaysWhatWasUsedBeforeIt() throws {
        let digest = try #require(sample.digest())
        #expect(digest.beforePauseLine(w, isToday: true) == "Before the pause: 600 MB of 1 GB used today.")
        #expect(digest.beforePauseLine(w, isToday: false) == "Before the pause: 600 MB of 1 GB used.")
    }

    @Test func leftLineSaysHowLongTheDataLasts() throws {
        #expect(try #require(sample.digest()).leftLine(w) == "left of 1 GB until midnight")
        var snapshot = sample.snapshot
        snapshot.todayLimit = 1_200 * .megabyte
        #expect(try #require(sample.digest(snapshot)).leftLine(w) == "left of 1.2 GB until midnight")
    }

    /// The sheet that adds the plan rounds its daily amount down too.
    @Test(
        arguments: [
            (50 * .gigabyte / 30, "1.6 GB", "1.6 gigabytes"), (.gigabyte, "1 GB", "1 gigabyte"),
            (999_900_000, "999 MB", "999 megabytes"),
        ] as [(Bytes, String, String)])
    func aPlanHasOneDailyAmount(limit: Bytes, shown: String, spoken: String) throws {
        var snapshot = sample.snapshot
        snapshot.todayTotal = .zero
        snapshot.todayLimit = limit
        let digest = try #require(sample.digest(snapshot))
        #expect(digest.leftLine(w) == "left of \(shown) until midnight")
        #expect(digest.todayFigure(w).lines == ["left of \(shown)", "until midnight"])
        #expect(digest.todayFigure(w).spoken.hasPrefix("Today: 0 megabytes used of \(spoken). \(spoken) left."))
        let sum = PlanSum(left: 0, days: 1, perDay: limit)
        #expect(sum.sentence(w).hasSuffix("About \(shown) a day."))
    }

    @Test func leftLineSaysWhatStoppedOnceTheDataIsUsedUp() throws {
        var snapshot = sample.snapshot
        snapshot.todayTotal = UsageTotals(bytesIn: .gigabyte, bytesOut: 0)
        #expect(
            try #require(sample.digest(snapshot)).leftLine(w)
                == "Apps are stopped until midnight. Always Allowed apps still work.")
    }

    @Test(arguments: [600, 1_300] as [Bytes])
    func leftLineSaysThatCountOnlyBlocksNothing(megabytes: Bytes) throws {
        var configuration = sample.configuration
        configuration.pause = Pause(mode: .countOnly)
        var snapshot = sample.snapshot
        snapshot.todayTotal = UsageTotals(bytesIn: megabytes * .megabyte, bytesOut: 0)
        #expect(
            try #require(sample.digest(snapshot, configuration)).leftLine(w)
                == "left of 1 GB. Just counting, no app is blocked.")
    }

    @Test func usedLine() throws {
        #expect(try #require(sample.digest()).usedLine(w) == "600 MB of 1 GB used")
        var snapshot = sample.snapshot
        snapshot.todayLimit = 1_200 * .megabyte
        #expect(try #require(sample.digest(snapshot)).usedLine(w) == "600 MB of 1.2 GB used")
    }

    @Test func usedNeverReadsAsTheLimitWhileSomeIsLeft() throws {
        var snapshot = sample.snapshot
        snapshot.todayLimit = 2 * .gigabyte
        snapshot.todayTotal = UsageTotals(bytesIn: 1_960 * .megabyte, bytesOut: 0)
        let digest = try #require(sample.digest(snapshot))
        #expect(digest.usedLine(w) == "1.9 GB of 2 GB used")
        #expect(digest.gaugeAccessibility(w) == "Today: 1.9 gigabytes used of 2 gigabytes. 40 megabytes left.")
        snapshot.todayTotal = UsageTotals(bytesIn: 2 * .gigabyte, bytesOut: 0)
        #expect(try #require(sample.digest(snapshot)).usedLine(w) == "2 GB of 2 GB used")
    }

    @Test func sumLine() throws {
        #expect(try #require(sample.digest()).sumLine(w) == "13 GB left for 13 days, so 1 GB a day")
        var snapshot = sample.snapshot
        snapshot.period?.daysLeft = 1
        snapshot.period?.usedBeforeToday = 29 * .gigabyte
        #expect(try #require(sample.digest(snapshot)).sumLine(w) == "1 GB left for 1 day, so 1 GB a day")
        snapshot.period = nil
        #expect(try #require(sample.digest(snapshot)).sumLine(w) == nil)
    }

    @Test func topUpLine() throws {
        #expect(try #require(sample.digest()).topUpLine(w) == nil)
        var configuration = sample.configuration
        configuration.topUps = [
            TopUp(planID: sample.planID, day: calendarDay("2026-12-01"), app: nil, bytes: .defaultTopUp)
        ]
        #expect(
            try #require(sample.digest(nil, configuration)).topUpLine(w)
                == "Includes 200 MB you added today. Tomorrow's data is worked out again from what's left.")
    }

    @Test func theHelpTagAddsTheTopUpAfterTheSum() throws {
        #expect(try #require(sample.digest()).helpTag(w) == "13 GB left for 13 days, so 1 GB a day")
        var configuration = sample.configuration
        configuration.topUps = [
            TopUp(planID: sample.planID, day: calendarDay("2026-12-01"), app: nil, bytes: .defaultTopUp)
        ]
        var snapshot = sample.snapshot
        snapshot.todayLimit = 1_200 * .megabyte
        let topUp = "Includes 200 MB you added today. Tomorrow's data is worked out again from what's left."
        #expect(
            try #require(sample.digest(snapshot, configuration)).helpTag(w)
                == "13 GB left for 13 days, so 1 GB a day\n\(topUp)")
        snapshot.period = nil
        #expect(try #require(sample.digest(snapshot, configuration)).helpTag(w) == topUp)
        #expect(try #require(sample.digest(snapshot)).helpTag(w) == "")
    }

    @Test func gaugeForVoiceOver() throws {
        #expect(
            try #require(sample.digest()).gaugeAccessibility(w)
                == "Today: 600 megabytes used of 1 gigabyte. 400 megabytes left.")
    }

    @Test func noticeLines() {
        let new = Notice.newApp(sample.dropbox, triedAt: sample.at("14:31"))
        #expect(new.title(name: "Dropbox", wording: w) == "Dropbox is new here")
        #expect(new.detail(w) == "Blocked at 14:31")
        let limit = Notice.limitReached(sample.xcode, limit: 200 * .megabyte)
        #expect(limit.title(name: "Xcode", wording: w) == "Xcode used its 200 MB")
        #expect(limit.detail(w) == "Stopped until midnight")
    }

    @Test func rowStatuses() {
        func line(_ app: AppKey, _ rule: AppRule?, _ cut: DropReason?, _ time: String?) -> AppLine {
            AppLine(app: app, today: 0, rule: rule, limit: rule?.dailyLimit, cut: cut, triedAt: time.map(sample.at))
        }
        let allowed = AppRule(state: .allowed)
        #expect(
            line(sample.dropbox, nil, .unknown, "14:31").status(over: false, wording: w)
                == "Blocked at 14:31")
        #expect(
            line(sample.slack, AppRule(state: .blocked), nil, "14:02").status(over: false, wording: w)
                == "Tried at 14:02")
        #expect(
            line(sample.xcode, AppRule(state: .allowed, dailyLimit: 200 * .megabyte), .appLimit, "14:20")
                .status(over: false, wording: w) == "Stopped until midnight")
        #expect(
            line(sample.mail, allowed, .allowance, "16:12").status(over: true, wording: w)
                == "Stopped: today's data is used up · tried at 16:12")
        #expect(
            line(sample.dns, AppRule(state: .essential), nil, nil).status(over: true, wording: w)
                == "Always allowed · still working")
        // A quiet day says nothing, whatever kind of app it is.
        #expect(line(sample.dns, AppRule(state: .essential), nil, nil).status(over: false, wording: w) == nil)
        #expect(line(sample.node, AppRule(state: .blocked), nil, nil).status(over: false, wording: w) == nil)
        #expect(line(sample.node, allowed, nil, nil).status(over: false, wording: w) == nil)
        #expect(line(sample.safari, allowed, nil, nil).status(over: false, wording: w) == nil)
    }

    @Test func compactStatusesDistinguishTheAppLimitFromThePlanLimit() {
        var line = AppLine(
            app: sample.xcode, today: 200 * .megabyte, rule: AppRule(state: .allowed),
            limit: 200 * .megabyte, cut: .appLimit, triedAt: sample.at("14:31"))
        #expect(line.status(over: false, wording: w, compact: true) == "App limit reached")
        #expect(line.status(over: false, wording: w) == "Stopped until midnight")
        line.cut = .allowance
        #expect(line.status(over: true, wording: w, compact: true) == "No data left today")
        line.cut = .unknown
        line.rule = nil
        #expect(line.status(over: false, wording: w, compact: true) == "Blocked at 14:31")
        line.triedAt = nil
        #expect(line.status(over: false, wording: w, compact: true) == "New app blocked")
        line.cut = nil
        line.rule = AppRule(state: .essential)
        #expect(line.status(over: true, wording: w, compact: true) == "Still working")
        #expect(line.status(over: false, wording: w, compact: true) == nil)
    }

    @Test func stateButtonsNameTheirAppAndState() {
        let xcode = AppLine(
            app: sample.xcode, today: 0, rule: AppRule(state: .allowed), limit: nil, cut: nil, triedAt: nil)
        #expect(xcode.stateAccessibilityLabel(name: "Xcode") == "Xcode, Allowed. Change state")
        let dropbox = AppLine(app: sample.dropbox, today: 0, rule: nil, limit: nil, cut: nil, triedAt: nil)
        #expect(dropbox.stateAccessibilityLabel(name: "Dropbox") == "Dropbox, New. Change state")
    }

    @Test func rowsOfAPlanTheMacIsNotOnReadWithoutUse() {
        let xcode = AppLine(
            app: sample.xcode, today: 0, rule: AppRule(state: .essential), limit: nil, cut: nil, triedAt: nil)
        #expect(xcode.ruleAccessibilityLabel(name: "Xcode") == "Xcode, always allowed.")
        let dropbox = AppLine(app: sample.dropbox, today: 0, rule: nil, limit: nil, cut: nil, triedAt: nil)
        #expect(dropbox.ruleAccessibilityLabel(name: "Dropbox") == "Dropbox, new.")
    }

    @Test func aPlansSumReadsAsOneSentence() {
        #expect(
            PlanSum(left: 13 * .gigabyte, days: 13, perDay: .gigabyte).sentence(w)
                == "13 GB left for 13 days. About 1 GB a day.")
    }

    @Test func twelveHourClock() {
        let us = Wording(locale: Locale(identifier: "en_US"), timeZone: TimeZone(identifier: "UTC")!)
        #expect(
            Notice.newApp(sample.dropbox, triedAt: sample.at("14:31")).detail(us) == "Blocked at 2:31\u{202F}PM"
        )
    }

    @Test func voiceOverWordingSpellsUnitsOut() {
        let voice = w.forVoiceOver
        #expect(voice.bytes(200 * .megabyte) == "200 megabytes")
        #expect(voice.bytes(1_200 * .megabyte) == "1.2 gigabytes")
        let xcode = AppLine(
            app: .identifier("com.apple.dt.Xcode"), today: 200 * .megabyte, rule: AppRule(state: .allowed),
            limit: 200 * .megabyte, cut: .appLimit, triedAt: nil)
        #expect(xcode.status(over: false, wording: voice) == "Stopped until midnight")
        #expect(w.bytes(200 * .megabyte) == "200 MB")
    }

    @Test func noticesReadAsSentences() {
        #expect(
            Notice.newApp(sample.dropbox, triedAt: sample.at("14:31")).accessibilityLabel(name: "Dropbox", wording: w)
                == "Dropbox is new here. Blocked at 14:31.")
        let cut = Notice.limitReached(.identifier("x"), limit: 200 * .megabyte)
        let label = cut.accessibilityLabel(name: "Xcode", wording: w)
        #expect(label == "Xcode used its 200 megabytes. Stopped until midnight.")
    }

    @Test func rowsReadNameUseStateAndNote() {
        let xcode = AppLine(
            app: .identifier("com.apple.dt.Xcode"), today: 200 * .megabyte, rule: AppRule(state: .allowed),
            limit: 200 * .megabyte, cut: .appLimit, triedAt: nil)
        #expect(
            xcode.accessibilityLabel(name: "Xcode", over: false, wording: w)
                == "Xcode, 200 megabytes today, allowed. Stopped until midnight.")
        let mail = AppLine(
            app: sample.dropbox, today: 0, rule: AppRule(state: .essential), limit: nil, cut: .allowance,
            triedAt: sample.at("16:12"))
        #expect(
            mail.accessibilityLabel(name: "Mail", over: true, wording: w)
                == "Mail, 0 megabytes today, always allowed. Stopped: today's data is used up. Tried at 16:12.")
        let photos = AppLine(app: sample.dropbox, today: 0, rule: nil, limit: nil, cut: nil, triedAt: nil)
        #expect(photos.accessibilityLabel(name: "Photos", over: false, wording: w) == "Photos, 0 megabytes today, new.")
    }

    @Test func planLineGivesSizeAndRenewal() throws {
        let plan = try #require(sample.configuration.plans.first)
        #expect(w.planLine(plan, on: sample.now) == "30 GB · renews 14 Dec")
        #expect(w.renewalLine(plan, on: sample.now) == "Renews 14 Dec")
    }

    @Test func planSummaryGivesSizePeriodAndNetworks() {
        #expect(w.planSummary(sample.plan) == "30 GB every 30 days · Wi\u{2011}Fi")
        let usb = NetworkID(interfaceType: .wired, gatewayMACBytes: [0x3e, 0x22, 0xfb, 0x10, 0x6c, 0x64])!
        let cable = NetworkID(interfaceType: .wired, gatewayMACBytes: [0x3e, 0x22, 0xfb, 0x10, 0x6c, 0x65])!
        #expect(
            w.planSummary(sample.plan.with(networks: [cable, sample.network, usb]))
                == "30 GB every 30 days · Wi\u{2011}Fi, Ethernet")
        let untyped = NetworkID(interfaceType: .other, gatewayMACBytes: [0x3e, 0x22, 0xfb, 0x10, 0x6c, 0x66])!
        #expect(w.planSummary(sample.plan.with(networks: [untyped])) == "30 GB every 30 days")
        let daily = Plan(name: "Daily", size: .gigabyte, periodDays: 1, startDay: calendarDay("2026-12-01"))
        #expect(w.planSummary(daily) == "1 GB every day")
    }

    @Test func addDataNamesItsAmount() {
        #expect(w.addData(.defaultTopUp) == "Add 200 MB")
        #expect(w.addData(.gigabyte) == "Add 1 GB")
    }

    @Test func pauseTitleGivesItsEnd() {
        #expect(w.pauseTitle(Pause(mode: .full, until: sample.at("15:10"))) == "Paused until 15:10")
        #expect(w.pauseTitle(Pause(mode: .full)) == "Paused until you turn it on")
    }
}
