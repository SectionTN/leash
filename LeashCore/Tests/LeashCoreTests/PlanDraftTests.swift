import Foundation
import Testing

@testable import LeashCore

struct PlanDraftTests {
    let sample = SampleDay()
    let english = Locale(identifier: "en_GB")
    let french = Locale(identifier: "fr_FR")

    @Test func switchingBetweenTwoWiFiNetworksKeepsTheirDraftsSeparate() throws {
        let other = try #require(NetworkID(interfaceType: .wifi, gatewayMACBytes: [2, 0, 0, 0, 0, 1]))
        var drafts = NetworkPlanDrafts()
        drafts[sample.network].name = "Phone"
        drafts[sample.network].sizeText = "30"
        drafts[sample.network].usedText = "5"
        drafts[sample.network].newApps = .allowAndCount
        let initial = drafts[sample.network]
        #expect(initial.isValid())
        let switched = Date()
        #expect(drafts[other].startDate >= switched)
        #expect(!drafts[other].isValid())
        #expect(drafts[other].name.isEmpty)
        #expect(drafts[other].used() == nil)
        #expect(drafts[other].newApps == nil)
        drafts[other].name = "Office"
        drafts[other].sizeText = "80"
        #expect(drafts[sample.network] == initial)
        #expect(drafts[other].size == 80 * .gigabyte)
    }

    @Test func aPlanFillsTheFields() {
        let draft = PlanDraft(plan: sample.plan, locale: english)
        #expect(draft.name == "iPhone hotspot")
        #expect(draft.sizeText == "30")
        #expect(draft.periodText == "30")
        #expect(draft.startDay == sample.plan.startDay)
        #expect(draft.usedText.isEmpty)
        #expect(draft.size == sample.plan.size)
        #expect(draft.periodDays == 30)
        #expect(draft.isValid())
    }

    @Test func startingUsageDistinguishesEmptyZeroAndInvalidInput() throws {
        var draft = PlanDraft(plan: sample.plan, locale: english)
        let empty = try #require(draft.newPlan(on: sample.network, at: sample.now))
        #expect(empty.correction == nil)
        draft.setUsedText("0", at: sample.now)
        let zero = try #require(draft.newPlan(on: sample.network, at: sample.now))
        #expect(zero.correction?.bytes == 0)
        draft.setUsedText("17 GB", at: sample.now)
        #expect(draft.newPlan(on: sample.network, at: sample.now) == nil)
    }

    @Test func addingAPlanAfterRenewalNeedsAFreshCarrierFigure() throws {
        let calendar = Calendar.leash
        let renewal = day("2026-12-14", calendar)
        var draft = PlanDraft(plan: sample.plan, locale: english)
        draft.startDate = day("2026-11-14", calendar)
        draft.setUsedText("17", at: renewal - 1)
        #expect(!draft.usageNeedsReview(at: renewal - 1))
        #expect(draft.newPlan(on: sample.network, at: renewal - 1) != nil)
        #expect(draft.usageNeedsReview(at: renewal))
        #expect(draft.newPlan(on: sample.network, at: renewal) == nil)
        #expect(draft.sumLine(now: renewal, wording: .current) == nil)
        draft.setUsedText("0.25", at: renewal)
        let renewed = try #require(draft.newPlan(on: sample.network, at: renewal))
        #expect(renewed.correction?.bytes == 250 * .megabyte)
        #expect(renewed.correction?.periodStart == calendarDay("2026-12-14"))
        draft.setUsedText("", at: renewal)
        let added = try #require(draft.newPlan(on: sample.network, at: renewal))
        #expect(added.correction == nil)
    }

    @Test(arguments: ["", "0", "400"])
    func fillingInThePeriodKeepsUsageEnteredFirst(invalidDays: String) throws {
        let now = day("2026-12-15 12:00", .leash)
        var draft = PlanDraft(plan: sample.plan, locale: english)
        draft.startDate = day("2026-12-14", .leash)
        draft.periodText = invalidDays
        draft.setUsedText("17", at: now)
        #expect(!draft.isValid())
        #expect(draft.newPlan(on: sample.network, at: now) == nil)
        draft.periodText = "2"
        draft.periodText = "28"

        let edited = draft.revising(sample.plan, now: now, calendar: .leash)
        #expect(!draft.usageNeedsReview(at: now))
        #expect(draft.usagePeriod == edited.period(containing: now, calendar: .leash))
        #expect(draft.sumLine(now: now, wording: .current) != nil)
        let added = try #require(draft.newPlan(on: sample.network, at: now))
        #expect(added.correction?.bytes == 17 * .gigabyte)
    }

    @Test func changingTheCompletedDurationNeedsAFreshTotal() {
        let now = day("2026-12-13 12:00", .leash)
        var draft = PlanDraft(plan: sample.plan, locale: english)
        draft.startDate = day("2026-11-16", .leash)
        draft.periodText = ""
        draft.setUsedText("17", at: now)
        draft.finishEditingDuration()
        draft.periodText = "2"
        draft.periodText = "28"
        draft.finishEditingDuration()
        #expect(!draft.usageNeedsReview(at: now))
        draft.periodText = "7"
        draft.finishEditingDuration()
        #expect(draft.usageNeedsReview(at: now))
        #expect(draft.newPlan(on: sample.network, at: now) == nil)
        draft.periodText = "28"
        #expect(!draft.usageNeedsReview(at: now))
    }

    @Test func fillingInThePeriodStillChecksWhenUsageWasEntered() throws {
        let now = day("2026-12-13 23:59", .leash)
        let renewal = day("2026-12-14 00:00", .leash)
        var draft = PlanDraft(plan: sample.plan, locale: english)
        draft.startDate = day("2026-11-16", .leash)
        draft.periodText = ""
        draft.setUsedText("17", at: now)
        draft.periodText = "28"
        #expect(!draft.usageNeedsReview(at: now))
        #expect(draft.usageNeedsReview(at: renewal))
        #expect(draft.newPlan(on: sample.network, at: renewal) == nil)
        draft.startDate = day("2026-11-15", .leash)
        #expect(draft.usageNeedsReview(at: now))
        draft.setUsedText("0", at: renewal)
        #expect(!draft.usageNeedsReview(at: renewal))
        draft.periodText = ""
        draft.setUsedText("", at: renewal)
        draft.periodText = "28"
        #expect(draft.usagePeriod == nil)
        #expect(try #require(draft.newPlan(on: sample.network, at: renewal)).correction == nil)
    }

    @Test func startingUsageFollowsTheBillingDatesWhileOtherFieldsChange() throws {
        let now = day("2026-12-15 12:00", .leash)
        var draft = PlanDraft(locale: english)
        draft.startDate = day("2026-12-14", .leash)
        draft.setUsedText("17", at: now)
        draft.name = "Phone"
        draft.sizeText = "30"
        #expect(!draft.usageNeedsReview(at: now))
        draft.periodText = "7"
        #expect(draft.usageNeedsReview(at: now))
        #expect(draft.newPlan(on: sample.network, at: now) == nil)
        draft.periodText = "30"
        #expect(!draft.usageNeedsReview(at: now))
        draft.startDate = day("2026-12-13", .leash)
        #expect(draft.usageNeedsReview(at: now))
        draft.setUsedText("", at: now)
        #expect(!draft.usageNeedsReview(at: now))
        let added = try #require(draft.newPlan(on: sample.network, at: now))
        #expect(added.name == "Phone")
        #expect(added.size == 30 * .gigabyte)
        #expect(added.correction == nil)
    }

    @Test func anUntouchedSizeSavesToTheByte() {
        let odd = Plan(name: "Odd", size: 1_234_567_891, periodDays: 7, startDay: calendarDay("2026-11-14"))
        #expect(PlanDraft(plan: odd, locale: english).sizeText == "1.234567891")
        let inFrench = PlanDraft(plan: odd, locale: french)
        #expect(inFrench.sizeText == "1,234567891")
        #expect(inFrench.size == 1_234_567_891)
        let big = Plan(name: "Big", size: 2_000 * .gigabyte, periodDays: 30, startDay: calendarDay("2026-11-14"))
        #expect(PlanDraft(plan: big, locale: english).sizeText == "2000")
    }

    @Test func fieldsOutOfRangeAreRefused() {
        var draft = PlanDraft(plan: sample.plan, locale: english)
        draft.name = "  "
        #expect(!draft.isValid())
        draft = PlanDraft(plan: sample.plan, locale: english)
        for size in ["0", "-5", "1000001", "lots"] {
            draft.sizeText = size
            #expect(!draft.isValid())
        }
        draft = PlanDraft(plan: sample.plan, locale: english)
        for days in ["0", "367", "2.5", "30abc"] {
            draft.periodText = days
            #expect(!draft.isValid())
        }
        draft.periodText = " 31 "
        #expect(draft.periodDays == 31)
    }

    @Test func aFigureMustBeTheWholeText() {
        var draft = PlanDraft(plan: sample.plan, locale: english)
        draft.usedText = "17.6abc"
        #expect(!draft.isValid())
        draft.sizeText = "30 GB"
        #expect(draft.sizeGB == nil)
        var inFrench = PlanDraft(plan: sample.plan, locale: french)
        inFrench.usedText = "17.6"
        #expect(!inFrench.isValid())
        inFrench.usedText = "17,6"
        #expect(inFrench.used() == 17_600_000_000)
    }

    @Test func usedSoFarOutOfRangeIsRefused() {
        var draft = PlanDraft(plan: sample.plan, locale: english)
        for text in ["-1", "1000001", "1e30", "lots"] {
            draft.usedText = text
            #expect(!draft.isValid())
            #expect(draft.used() == nil)
        }
        draft.usedText = "17.6"
        #expect(draft.isValid())
        #expect(draft.used() == 17_600_000_000)
        draft.usedText = "  "
        #expect(draft.isValid())
        #expect(draft.used() == nil)
    }

    @Test func aPlanCannotRoundDownToZeroBytes() {
        var draft = PlanDraft(plan: sample.plan, locale: english)
        draft.sizeText = "0.0000000001"
        #expect(draft.sizeGB == nil)
        #expect(!draft.isValid())
        #expect(draft.sumLine(now: sample.now, wording: .current) == nil)
        draft.sizeText = "0.000000001"
        #expect(draft.isValid())
        #expect(draft.size == 1)
        draft.usedText = "0"
        #expect(draft.used() == 0)
    }

    @Test func amountsKeepTheirBytesAcrossNumberFormats() {
        for id in ["fr_FR", "de_DE", "ar_TN", "en_US", "en_IN"] {
            let locale = Locale(identifier: id)
            var draft = PlanDraft(plan: sample.plan, locale: locale)
            for value: Bytes in [1, 90_000_009, 1_000_000_001, 999_999_999_999_999] {
                draft.sizeText = PlanDraft.fieldText(value, locale: locale)
                draft.usedText = draft.sizeText
                #expect(draft.isValid())
                #expect(draft.size == value)
                #expect(draft.used() == value)
            }
        }
    }

    @Test func textInATurnedOffFieldIsNeitherCheckedNorSaved() {
        var draft = PlanDraft(plan: sample.plan, locale: english)
        draft.usedText = "lots"
        #expect(draft.isValid(usedEnabled: false))
        draft.usedText = "5"
        #expect(draft.used(usedEnabled: false) == nil)
        #expect(draft.used(usedEnabled: true) == 5 * .gigabyte)
    }

    @Test func theNameIsSavedWithoutOuterSpaces() {
        var draft = PlanDraft(plan: sample.plan, locale: english)
        draft.name = "  Phone  "
        #expect(draft.trimmedName == "Phone")
    }

    @Test func leashsCountHintHasOneDecimalPlace() {
        #expect(PlanDraft.usedHint(17_623_456_789, locale: english) == "17.6")
        #expect(PlanDraft.usedHint(600 * .megabyte, locale: french) == "0,6")
        #expect(PlanDraft.usedHint(30 * .gigabyte, locale: english) == "30")
    }
}
