import Foundation
import Testing

@testable import LeashCore

struct MomentTextTests {
    let sample = SampleDay()
    let w = Wording(locale: Locale(identifier: "en_GB"), timeZone: TimeZone(identifier: "UTC")!)
    let names: (AppKey) -> String = { app in
        [
            "figma": "Figma", "linear": "Linear", "notion": "Notion", "spotify": "Spotify", "zoom": "Zoom",
            "dropbox": "Dropbox",
        ][app.shortName] ?? app.shortName
    }
    let firstOfDecember = calendarDay("2026-12-01")

    func buttons(_ moment: Moment) -> [String] {
        moment.category.buttons.map { $0.title(addAmount: 200 * .megabyte, wording: w) }
    }

    @Test func usedUpReadsLikeTheDesign() {
        let moment = Moment.usedUp(plan: sample.planID, planName: "iPhone hotspot", day: firstOfDecember)
        #expect(
            moment.text(appName: names, wording: w)
                == MomentText(
                    title: "Today's data is used up",
                    body: "Apps on iPhone hotspot are stopped until midnight. Always Allowed apps still work."))
        #expect(buttons(moment) == ["Add 200 MB", "Open Leash"])
        #expect(moment.playsSound)
    }

    @Test func aSummaryNamesThreeAppsThenCountsTheRest() {
        let three = Moment.newApps(
            plan: sample.planID, planName: "iPhone hotspot",
            apps: ["zoom", "figma", "spotify"].map { AppKey.named($0) })
        #expect(three.text(appName: names, wording: w).title == "3 new apps blocked")
        #expect(
            three.text(appName: names, wording: w).body
                == "Figma, Spotify and Zoom tried to use data on iPhone hotspot.")
        let five = Moment.newApps(
            plan: sample.planID, planName: "iPhone hotspot",
            apps: ["zoom", "figma", "spotify", "notion", "linear"].map { AppKey.named($0) })
        #expect(
            five.text(appName: names, wording: w).body
                == "Figma, Linear, Notion and 2 more tried to use data on iPhone hotspot.")
        var us = w
        us.locale = Locale(identifier: "en_US")
        #expect(
            five.text(appName: names, wording: us).body
                == "Figma, Linear, Notion, and 2 more tried to use data on iPhone hotspot.")
    }

    @Test func everyMomentHasItsWords() {
        let cases: [(Moment, String, String, [String])] = [
            (
                .eightyPercent(
                    plan: sample.planID, planName: "iPhone hotspot", left: 200 * .megabyte, day: firstOfDecember),
                "80% of today's data is used", "200 MB left today on iPhone hotspot.", []
            ),
            (
                .newApp(plan: sample.planID, planName: "iPhone hotspot", app: sample.dropbox),
                "Dropbox is blocked", "It's new on iPhone hotspot. Allow it to use data?", ["Allow", "Keep Blocked"]
            ),
            (
                .newApps(plan: sample.planID, planName: "iPhone hotspot", apps: [sample.dropbox, .named("zoom")]),
                "2 new apps blocked", "Dropbox and Zoom tried to use data on iPhone hotspot.", ["Review"]
            ),
            (
                .appLimit(plan: sample.planID, app: sample.xcode, limit: 200 * .megabyte, day: firstOfDecember),
                "Xcode used its 200 MB for today", "It's stopped until midnight.", ["Add 200 MB"]
            ),
            (
                .renewed(
                    plan: sample.planID, planName: "iPhone hotspot", left: 30 * .gigabyte, days: 30,
                    perDay: .gigabyte),
                "iPhone hotspot renewed", "30 GB for the next 30 days. About 1 GB a day.", []
            ),
            (
                .hotspot(sample.network), "This looks like a hotspot",
                "Add its data plan so Leash can keep it in check.", ["Add Data Plan…", "No Data Plan"]
            ),
            (
                .stopped(.off), "Leash is off", "macOS turned Leash off. Open Leash to turn it back on.",
                ["Open Leash"]
            ),
            (
                .stopped(.notResponding), "Leash stopped responding",
                "Blocking may still be on. Open Leash to try again or turn it off.", ["Open Leash"]
            ),
        ]
        for (moment, title, body, titles) in cases {
            #expect(moment.text(appName: names, wording: w) == MomentText(title: title, body: body))
            #expect(buttons(moment) == titles)
            #expect(moment.playsSound == false)
        }
    }

    @Test func switchesReadInTheOrderADayGoes() {
        #expect(
            MomentKind.allCases.map(\.settingTitle) == [
                "Today's data is 80% used", "Today's data is used up", "A new app is blocked",
                "An app reaches its own limit", "A data plan renews", "I join a hotspot with no data plan",
                "Leash turns off or stops responding",
            ])
        #expect(
            MomentKind.allCases.map(\.settingNote) == [
                nil, nil, "At most one every 10 minutes.", nil, nil, "Once per network.", nil,
            ])
    }

    @Test func aPlansNotificationsStackTogetherAndLeashsApart() {
        let usedUp = Moment.usedUp(plan: sample.planID, planName: "iPhone hotspot", day: firstOfDecember)
        #expect(usedUp.threadIdentifier == sample.planID.uuidString)
        #expect(Moment.hotspot(sample.network).threadIdentifier == "leash")
        #expect(Moment.stopped(.off).threadIdentifier == "leash")
    }

    @Test func todaysDataReplacesItsLastNotificationAndNothingElse() {
        let usedUp = Moment.usedUp(plan: sample.planID, planName: "iPhone hotspot", day: firstOfDecember)
        let eighty = Moment.eightyPercent(
            plan: sample.planID, planName: "iPhone hotspot", left: 200 * .megabyte, day: firstOfDecember)
        let tomorrow = Moment.usedUp(plan: sample.planID, planName: "iPhone hotspot", day: calendarDay("2026-12-02"))
        #expect(usedUp.requestIdentifier == eighty.requestIdentifier)
        let others: [Moment] = [
            tomorrow, .newApp(plan: sample.planID, planName: "iPhone hotspot", app: sample.xcode),
            .appLimit(plan: sample.planID, app: sample.xcode, limit: 200 * .megabyte, day: firstOfDecember),
            .newApps(plan: sample.planID, planName: "iPhone hotspot", apps: [sample.xcode, sample.dropbox]),
            .hotspot(sample.network), .stopped(.off),
        ]
        #expect(Set(([usedUp] + others).map(\.requestIdentifier)).count == others.count + 1)
    }

    @Test func buttonsFitAndSayWhetherTheyOpenLeash() {
        #expect(MomentCategory.allCases.allSatisfy { $0.buttons.count <= 2 })
        #expect(MomentButton.allCases.filter(\.opensLeash) == [.openLeash, .review, .addPlan])
    }

    @Test func aTargetNamesWhatItsButtonsChange() throws {
        let limit = Moment.appLimit(
            plan: sample.planID, app: sample.xcode, limit: 200 * .megabyte, day: firstOfDecember)
        let target = MomentTarget(
            kind: .appLimit, plan: sample.planID, app: sample.xcode, day: firstOfDecember, limit: 200 * .megabyte)
        #expect(limit.target == target)
        #expect(try JSONDecoder.leash.decode(MomentTarget.self, from: JSONEncoder.leash.encode(target)) == target)
        #expect(
            Moment.newApp(plan: sample.planID, planName: "iPhone hotspot", app: sample.dropbox).target
                == MomentTarget(kind: .newApps, plan: sample.planID, app: sample.dropbox, day: nil))
        #expect(
            Moment.hotspot(sample.network).target
                == MomentTarget(kind: .hotspot, plan: nil, app: nil, day: nil, network: sample.network))
    }
}
