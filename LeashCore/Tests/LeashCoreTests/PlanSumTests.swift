import Foundation
import Testing

@testable import LeashCore

struct PlanSumTests {
    let sample = SampleDay()
    let wording = Wording(locale: Locale(identifier: "en_GB"), timeZone: TimeZone(identifier: "UTC")!)
    let now = day("2026-12-17 14:31", .leash)

    /// 30 GB from November 30, which is on its 18th day.
    private var plan: Plan {
        Plan(name: "Phone", size: 30 * .gigabyte, periodDays: 30, startDay: calendarDay("2026-11-30"))
    }

    private func draft(size: String = "30", used: String = "") -> PlanDraft {
        var draft = PlanDraft(plan: plan, locale: Locale(identifier: "en_GB"))
        draft.sizeText = size
        draft.setUsedText(used, at: now)
        return draft
    }

    @Test func aNewPlanSplitsWhatIsLeftOverItsDays() throws {
        let sum = try #require(draft(used: "17").sum(now: now))
        #expect(sum == PlanSum(left: 13 * .gigabyte, days: 13, perDay: .gigabyte))
        #expect(sum.perDayLine(wording) == "a day, for 13 days")
        #expect(sum.leftLine(wording) == "13 GB left for 13 days")
        #expect(draft(used: "17").sumLine(now: now, wording: wording) == "13 GB left for 13 days. About 1 GB a day.")
        #expect(sum.mood == .room)
    }

    @Test func everyKeyGivesItsOwnResultOrNone() {
        var draft = draft(size: "")
        #expect(draft.sum(now: now) == nil)
        draft.sizeText = "2"
        #expect(draft.sum(now: now)?.left == 2 * .gigabyte)
        draft.sizeText = "26"
        #expect(draft.sum(now: now)?.perDay == 2 * .gigabyte)
        draft.sizeText = "26x"
        #expect(draft.sum(now: now) == nil)
        draft.sizeText = "26"
        draft.name = " "
        #expect(draft.sum(now: now) == nil)
        draft.name = "Phone"
        draft.periodText = ""
        #expect(draft.sum(now: now) == nil)
    }

    @Test func aPlanWithNothingLeftGivesNothingADay() throws {
        let sum = try #require(draft(used: "31").sum(now: now))
        #expect(sum == PlanSum(left: 0, days: 13, perDay: 0))
        #expect(sum.mood == .spent)
    }

    @Test func theLastDayGetsAllThatIsLeft() throws {
        var draft = draft(used: "")
        draft.startDate = day("2026-11-18", .leash)
        draft.setUsedText("28", at: now)
        let sum = try #require(draft.sum(now: now))
        #expect(sum.perDay == 2 * .gigabyte)
        #expect(sum.perDayLine(wording) == "a day, for 1 day")
    }

    @Test func anEditKeepsTheAllowanceOfToday() {
        // 17 GB before today and 600 MB today. Today's data never makes the day itself smaller.
        let counted: Bytes = 17_600 * .megabyte
        let today: Bytes = 600 * .megabyte
        let whole = PlanSum(left: 13 * .gigabyte, days: 13, perDay: .gigabyte)
        #expect(draft().sum(editing: plan, counted: counted, today: today, now: now) == whole)
        #expect(draft(used: "17.6").sum(editing: plan, counted: counted, today: today, now: now) == whole)
        // The carrier's figure takes the place of Leash's count.
        let carrier = draft(used: "4.6")
        #expect(carrier.sum(editing: plan, counted: counted, today: today, now: now)?.perDay == 2 * .gigabyte)
        #expect(carrier.sum(editing: plan, counted: nil, today: today, now: now)?.perDay == 2 * .gigabyte)
        // A figure under today's data says nothing was used before today.
        let fresh = draft(used: "0")
        #expect(fresh.sum(editing: plan, counted: counted, today: today, now: now)?.left == 30 * .gigabyte)
    }

    @Test func anEditWithoutACountShowsNoFigure() {
        #expect(draft().sum(editing: plan, counted: nil, today: 0, now: now) == nil)
        #expect(draft(used: "4").sum(editing: plan, counted: nil, today: nil, now: now) == nil)
        #expect(draft(size: "0").sum(editing: plan, counted: 0, today: 0, now: now) == nil)
    }

    @Test func anEditFollowsItsDatesAndRefusesAFigureFromAnotherPeriod() {
        var draft = draft(used: "4")
        #expect(draft.sum(editing: plan, counted: nil, today: 0, now: now)?.days == 13)
        draft.startDate = day("2026-12-08", .leash)
        #expect(draft.sum(editing: plan, counted: nil, today: 0, now: now) == nil)
        draft.setUsedText("8", at: now)
        draft.sizeText = "50"
        #expect(
            draft.sum(editing: plan, counted: nil, today: 0, now: now)
                == PlanSum(left: 42 * .gigabyte, days: 21, perDay: 2 * .gigabyte))
    }
}
