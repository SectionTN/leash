import Foundation
import Testing

@testable import LeashCore

struct MenuBarTextTests {
    let sample = SampleDay()
    let w = Wording(locale: Locale(identifier: "en_GB"), timeZone: TimeZone(identifier: "UTC")!)

    func status(used megabytes: Bytes, limit: Bytes = .gigabyte) throws -> LeashStatus {
        var snapshot = sample.snapshot
        snapshot.todayTotal = UsageTotals(bytesIn: megabytes * .megabyte, bytesOut: 0)
        snapshot.todayLimit = limit
        return .onPlan(try #require(sample.digest(snapshot)))
    }

    @Test func menuBarTextFollowsTheStyle() throws {
        let status = LeashStatus.onPlan(try #require(sample.digest()))
        #expect(status.menuBarText(.dataLeft, wording: w) == "400 MB")
        #expect(status.menuBarText(.percentUsed, wording: w) == "60%")
        #expect(status.menuBarText(.iconOnly, wording: w) == nil)
        #expect(LeashStatus.filterOff.menuBarText(.dataLeft, wording: w) == nil)
    }

    @Test func dataLeftRoundsDown() throws {
        #expect(try status(used: 350, limit: 2 * .gigabyte).menuBarText(.dataLeft, wording: w) == "1.6 GB")
    }

    @Test func percentNeverReadsFullWhileDataIsLeft() throws {
        #expect(try status(used: 999).menuBarText(.percentUsed, wording: w) == "99%")
        #expect(try status(used: 1_200).menuBarText(.percentUsed, wording: w) == "100%")
        #expect(try status(used: 0, limit: 0).menuBarText(.percentUsed, wording: w) == "100%")
    }

    @Test func percentFollowsTheLocale() throws {
        let french = Wording(locale: Locale(identifier: "fr_FR"), timeZone: TimeZone(identifier: "UTC")!)
        let text = try status(used: 600).menuBarText(.percentUsed, wording: french)
        #expect(text == 60.formatted(.percent.locale(french.locale)))
        #expect(text != "60%")
    }

    @Test func stylesHaveTheirSettingsTitles() {
        #expect(MenuBarText.allCases.map(\.title) == ["Icon Only", "Icon and Data Left", "Icon and Percent Used"])
    }
}
