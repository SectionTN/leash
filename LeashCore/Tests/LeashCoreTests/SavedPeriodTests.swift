import Foundation
import Testing

@testable import LeashCore

struct SavedPeriodTests {
    let sample = SampleDay()

    let status = HistoryStatus()

    func periodQuery(_ plan: Plan) -> PeriodQuery {
        PeriodQuery(plan: plan, now: now, calendar: calendar, revision: status.revision(for: plan.id)!)
    }

    var plan: Plan { sample.plan }
    var calendar: Calendar { sample.utc }
    var now: Date { sample.now }
    var disconnected: FilterSnapshot {
        var snapshot = sample.snapshot
        snapshot.planID = nil
        snapshot.historyStatus = status
        return snapshot
    }

    func hour(_ date: String, _ megabytes: Bytes) -> HourUsage {
        HourUsage(start: day(date, calendar), totals: UsageTotals(bytesIn: megabytes * .megabyte, bytesOut: 0))
    }

    var history: UsageHistory {
        let hours = [
            hour("2026-11-13 23:00", 500), hour("2026-11-14 00:00", 17_000),
            hour("2026-12-01 10:00", 600), hour("2026-12-14 00:00", 500),
        ]
        return UsageHistory(hours: hours, apps: [], firstHour: hours.first?.start)
    }

    @Test func onlyTheSelectedPlansPendingBytesDelayItsRead() {
        var snapshot = sample.snapshot
        func source() -> PeriodSource {
            PeriodSource(plan: plan, snapshot: snapshot, now: now, calendar: calendar)
        }
        #expect(source() == .live)
        snapshot.storage = .failing
        #expect(source() == .storageFailed)
        #expect(source().correctionFailure(since: .live) == .usageStorage)
        snapshot.storage = .saved
        snapshot.period = nil
        #expect(source() == .unsupported)
        snapshot.planID = UUID()
        #expect(source() == .unsupported)
        snapshot.historyStatus = status
        snapshot.historyStatus?.unsavedPlans = [plan.id]
        #expect(source() == .saving)
        snapshot.historyStatus = status
        #expect(source() == .history(periodQuery(plan)))
        snapshot.historyStatus?.unsavedPlans = [UUID()]
        #expect(source() == .history(periodQuery(plan)))
        snapshot.storage = .failing
        #expect(source() == .storageFailed)
        snapshot.storage = .saved
        snapshot.serviceVersion = 1
        #expect(source() == .unsupported)
        #expect(PeriodSource(plan: plan, snapshot: nil, now: now, calendar: calendar) == .offline)
    }

    @Test func aSaveDistinguishesSwitchingNetworksFromNewUsage() {
        let saved = PeriodSource.history(periodQuery(plan))
        let midnight = day("2026-12-02 00:00", calendar)
        let nextDay = PeriodSource(plan: plan, snapshot: disconnected, now: midnight, calendar: calendar)
        let updated = PeriodSource.history(PeriodQuery(plan: plan, now: now, calendar: calendar, revision: UUID()))

        #expect(PeriodSource.live.correctionFailure(since: .live) == nil)
        #expect(saved.correctionFailure(since: saved) == nil)
        #expect(PeriodSource.live.correctionFailure(since: saved) == .networkChanged)
        #expect(saved.correctionFailure(since: .live) == .networkChanged)
        #expect(nextDay.correctionFailure(since: saved) == .usageChanged)
        #expect(updated.correctionFailure(since: saved) == .usageChanged)
    }

    @Test func aSaveReportsWhyTheLatestCountIsUnavailable() {
        let saved = PeriodSource.history(periodQuery(plan))
        var latest = disconnected
        func problem() -> PlanEditFailure? {
            PeriodSource(plan: plan, snapshot: latest, now: now, calendar: calendar).correctionFailure(since: saved)
        }
        latest.historyStatus?.unsavedPlans = [plan.id]
        #expect(problem() == .savingUsage)
        latest.storage = .failing
        #expect(problem() == .usageStorage)
        latest.serviceVersion = 1
        #expect(problem() == .unsupportedUsage)
        latest.configured = false
        #expect(problem() == .offline)
        #expect(PeriodSource.offline.correctionFailure(since: .offline) == .offline)
    }

    @Test func aSavedPeriodMatchesTheLiveFigureAndHistory() throws {
        let query = periodQuery(plan)
        let reading = query.read(history)
        let wording = Wording(locale: Locale(identifier: "en_GB"), timeZone: calendar.timeZone)
        let current = try #require(sample.digest())
        #expect(reading.used(for: plan) == 17_600 * .megabyte)
        let saved = reading.figure(for: plan, on: now, wording: wording)
        let live = try #require(current.periodFigure(wording))
        #expect(saved.left == live.left)
        #expect(saved.spoken == live.spoken)
        #expect(saved.lines == ["left of 30 GB", "renews 14 Dec"])
        let previous = UsageCorrection(periodStart: plan.startDay, bytes: 3 * .gigabyte)
        let corrected = plan.with(correction: previous)
        let historyView = PlanHistory(
            plan: corrected, period: corrected.period(containing: now, calendar: calendar),
            history: history, snapshot: nil, now: now, calendar: calendar)
        #expect(reading.used(for: corrected) == historyView.used)
        #expect(reading.used(for: corrected) == 20_600 * .megabyte)
        #expect(
            reading.used(
                for: plan.with(
                    correction: UsageCorrection(
                        periodStart: plan.startDay,
                        bytes: -20 * .gigabyte))) == 600 * .megabyte)
    }

    @Test func replacingACorrectionUsesTheOriginalCountAndLeavesOtherPlansAlone() throws {
        let reading = periodQuery(plan).read(history)
        let corrected = plan.with(correction: UsageCorrection(periodStart: plan.startDay, bytes: 2 * .gigabyte))
        let revised = try #require(
            reading.correcting(corrected, to: 16 * .gigabyte, snapshot: disconnected, now: now, calendar: calendar))
        #expect(revised.correction == UsageCorrection(periodStart: plan.startDay, bytes: -1_600 * .megabyte))
        #expect(reading.used(for: revised) == 16 * .gigabyte)
        let second = Plan(name: "Office", size: plan.size, periodDays: plan.periodDays, startDay: plan.startDay)
        #expect(reading.correcting(second, to: 0, snapshot: disconnected, now: now, calendar: calendar) == nil)
    }

    @Test func aDraftWithNewDatesNeedsItsOwnCount() throws {
        let reading = periodQuery(plan).read(history)
        let edited = plan.edited(
            name: "Office", size: plan.size, periodDays: 14, startDay: calendarDay("2026-11-30"),
            on: now, calendar: calendar)
        #expect(reading.correcting(edited, to: .gigabyte, snapshot: disconnected, now: now, calendar: calendar) == nil)
        let updated = periodQuery(edited).read(history)
        let revised = try #require(
            updated.correcting(edited, to: .gigabyte, snapshot: disconnected, now: now, calendar: calendar))
        #expect(revised.correction == UsageCorrection(periodStart: edited.startDay, bytes: 400 * .megabyte))
    }

    @Test func midnightInvalidatesAnEditEvenWhenTheBillingPeriodIsUnchanged() {
        let reading = periodQuery(plan).read(history)
        let tomorrow = day("2026-12-02 00:00", calendar)
        #expect(reading.correcting(plan, to: 0, snapshot: disconnected, now: tomorrow, calendar: calendar) == nil)
        #expect(
            reading.correcting(
                plan, to: 0, snapshot: disconnected, now: day("2026-12-14", calendar), calendar: calendar) == nil)
    }

    @Test func aFigureTypedBeforeRenewalCannotFollowTheEditorIntoTheNewPeriod() {
        var draft = PlanDraft(plan: plan, locale: Locale(identifier: "en_GB"))
        let renewal = day("2026-12-14 00:00", calendar)
        draft.usedText = "17.6"
        draft.usagePeriod = plan.period(containing: renewal - 1, calendar: calendar)
        #expect(draft.usageMatches(plan, at: renewal - 1, calendar: calendar))
        let renewed = draft.revising(plan, now: renewal, calendar: calendar)
        #expect(!draft.usageMatches(renewed, at: renewal, calendar: calendar))
        draft.usedText = ""
        #expect(draft.usageMatches(renewed, at: renewal, calendar: calendar))
        draft.usedText = "0.2"
        draft.usagePeriod = renewed.period(containing: renewal, calendar: calendar)
        #expect(draft.usageMatches(renewed, at: renewal, calendar: calendar))
    }

    @Test func anEmptyHistoryCanStartWithACarrierFigure() throws {
        let empty = UsageHistory(hours: [], apps: [], firstHour: nil)
        let reading = periodQuery(plan).read(empty)
        #expect(reading.used(for: plan) == 0)
        let revised = try #require(
            reading.correcting(plan, to: 2 * .gigabyte, snapshot: disconnected, now: now, calendar: calendar))
        #expect(reading.used(for: revised) == 2 * .gigabyte)
        let shown = PlanHistory(
            plan: revised, period: revised.period(containing: now, calendar: calendar),
            history: empty, snapshot: nil, now: now, calendar: calendar)
        #expect(!shown.isEmpty)
        #expect(shown.used == reading.used(for: revised))
    }

    @Test func joiningAPlanOrLosingTheStoreWhileReadingInvalidatesACorrection() {
        let reading = periodQuery(plan).read(history)
        var latest = sample.snapshot
        latest.historyStatus = status
        func allowed() -> Bool {
            reading.correcting(plan, to: .gigabyte, snapshot: latest, now: now, calendar: calendar) != nil
        }
        #expect(!allowed())
        latest.planID = nil
        #expect(allowed())
        latest.storage = .failing
        #expect(!allowed())
        latest.storage = .saved
        latest.historyStatus?.unsavedPlans = [plan.id]
        #expect(!allowed())
    }

    @MainActor
    @Test func aLateReadCannotReplaceTheNextPlan() async {
        let loader = PeriodLoader()
        let first = periodQuery(plan)
        let another = Plan(name: "Office", size: plan.size, periodDays: 30, startDay: plan.startDay)
        let second = periodQuery(another)
        await loader.load(.history(first)) { _ in
            await loader.load(.history(second)) { _ in .success(history) }
            return .success(history)
        }
        #expect(loader.state(for: .history(first)) == .loading)
        #expect(loader.state(for: .history(second)) == .loaded(second.read(history)))
    }

    @MainActor
    @Test func failedReadsAndNetworkChangesInvalidatePreviousFigures() async {
        let loader = PeriodLoader()
        let query = periodQuery(plan)
        let source = PeriodSource.history(query)
        await loader.load(source) { _ in .success(history) }
        #expect(loader.state(for: source) == .loaded(query.read(history)))
        await loader.load(source) { _ in .failure(.unreachable) }
        #expect(loader.state(for: source) == .failed)
        for unavailable in [PeriodSource.live, .offline, .saving, .unsupported, .storageFailed] {
            await loader.load(source) { _ in .success(history) }
            await loader.load(unavailable) { _ in
                Issue.record("A plan without saved usage should not request history")
                return .failure(.unreachable)
            }
            #expect(loader.state(for: source) == .loading)
        }
    }

    @MainActor
    @Test func aFailedReadFromBeforeReconnectCannotReplaceAFreshCount() async {
        let loader = PeriodLoader()
        let query = periodQuery(plan)
        let source = PeriodSource.history(query)
        await loader.load(source) { _ in
            await loader.load(.offline) { _ in
                Issue.record("An offline plan requested history")
                return .failure(.unreachable)
            }
            await loader.load(source) { _ in .success(history) }
            return .failure(.unreachable)
        }
        #expect(loader.state(for: source) == .loaded(query.read(history)))
        await loader.load(source) { _ in .failure(.refused("History unavailable")) }
        #expect(loader.state(for: source) == .failed)
        await loader.load(source) { _ in .success(history) }
        #expect(loader.state(for: source) == .loaded(query.read(history)))
    }

    @Test func editingTheScheduleUsesTheDraftDatesAndKeepsTheOriginalCorrectionUntilReplaced() {
        let corrected = plan.with(correction: UsageCorrection(periodStart: plan.startDay, bytes: .gigabyte))
        var draft = PlanDraft(plan: corrected)
        draft.periodText = "7"
        let edited = draft.revising(corrected, now: now, calendar: calendar)
        #expect(edited.id == plan.id)
        #expect(edited.periodDays == 7)
        #expect(edited.networks == plan.networks)
        #expect(edited.correction == UsageCorrection(periodStart: calendarDay("2026-11-28"), bytes: .gigabyte))
        #expect(periodQuery(edited).request.from == day("2026-11-28", calendar))
    }
}
