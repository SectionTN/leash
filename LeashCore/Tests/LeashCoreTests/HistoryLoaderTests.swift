import Foundation
import Testing

@testable import LeashCore

struct HistoryLoaderTests {
    let sample = SampleDay()

    @MainActor
    @Test func leavingAPlanKeepsTheLiveCountUntilTheLastBytesReachHistory() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("usage.sqlite")
        let archive = UsageArchive(url: url)
        let reader = UsageReader(url: url)
        let loader = HistoryLoader()
        let now = sample.now
        let request = HistoryPosition().request(plan: sample.plan, now: now, calendar: sample.utc)
        var snapshot = sample.snapshot
        snapshot.period?.countedBeforeToday = 0
        snapshot.period?.usedBeforeToday = 0
        var last: HistoryQuery?
        var reads = 0
        func total() async throws -> Bytes {
            snapshot.historyStatus = archive.historyStatus
            let query = loader.query(request, reachable: true, snapshot: snapshot, now: now, retry: 0)
            loader.observe(snapshot, for: request.planID, at: now)
            if query != last {
                last = query
                await loader.load(query) {
                    reads += 1
                    return Result { try reader.history(request) }.mapError { _ in .unreachable }
                }
            }
            guard case .loaded(let data) = loader.state(for: request) else { throw UsageReaderError.unavailable }
            return PlanHistory(
                plan: sample.plan, period: sample.plan.period(containing: now, calendar: sample.utc), history: data,
                snapshot: loader.liveSnapshot(for: request.planID, now: now, calendar: sample.utc),
                now: now, calendar: sample.utc
            ).used
        }
        func record(_ megabytes: Bytes, planID: UUID) {
            archive.record(
                [sample.safari: UsageTotals(bytesIn: megabytes * .megabyte, bytesOut: 0)], planID: planID,
                at: now, calendar: sample.utc)
        }

        record(400, planID: request.planID)
        archive.flush()
        snapshot.todayTotal.bytesIn = 400 * .megabyte
        #expect(try await total() == 400 * .megabyte)
        record(200, planID: request.planID)
        snapshot.todayTotal.bytesIn = 600 * .megabyte
        #expect(try await total() == 600 * .megabyte)
        snapshot.planID = nil
        snapshot.todayTotal = .zero
        #expect(try await total() == 600 * .megabyte)
        #expect(reads == 1)
        record(20, planID: request.planID)
        archive.flush()
        #expect(try await total() == 620 * .megabyte)
        #expect(reads == 2)
        record(100, planID: UUID())
        archive.flush()
        #expect(try await total() == 620 * .megabyte)
        #expect(reads == 2)
        guard
            case .history(let saved) = PeriodSource(
                plan: sample.plan, snapshot: snapshot, now: now, calendar: sample.utc)
        else {
            Issue.record("Expected saved usage for the disconnected plan")
            return
        }
        let period = saved.read(try reader.history(saved.request))
        #expect(try await total() == period.used(for: sample.plan))
    }

    @MainActor
    @Test func aBackgroundWindowReadsUntilItHasTheHours() async {
        let loader = HistoryLoader()
        let request = HistoryPosition().request(plan: sample.plan, now: sample.now, calendar: sample.utc)
        func query(reachable: Bool) -> HistoryQuery {
            loader.query(request, reachable: reachable, snapshot: sample.snapshot, now: sample.now, retry: 0)
        }
        #expect(loader.needsRead(request, inFront: false))
        await loader.load(query(reachable: false)) { .failure(.unreachable) }
        #expect(loader.state(for: request) == .failed(.unreachable))
        #expect(query(reachable: false) != query(reachable: true))
        #expect(loader.needsRead(request, inFront: false))
        await loader.load(query(reachable: true)) { .success(UsageHistory(hours: [], apps: [], firstHour: nil)) }
        #expect(!loader.needsRead(request, inFront: false))
        #expect(loader.needsRead(request, inFront: true))
    }

    @MainActor
    @Test func onlyTheCurrentRangeWaitsForAHealthyStoreToFinishWriting() {
        let loader = HistoryLoader()
        let position = HistoryPosition()
        let current = position.request(plan: sample.plan, now: sample.now, calendar: sample.utc)
        let past = HistoryRequest(planID: current.planID, from: current.from - 86400, to: current.from)
        var snapshot = sample.snapshot
        func query(_ request: HistoryRequest) -> HistoryQuery {
            loader.query(request, reachable: true, snapshot: snapshot, now: sample.now, retry: 0)
        }
        let live = query(current)
        let earlier = query(past)
        snapshot.historyStatus = HistoryStatus()
        snapshot.historyStatus?.unsavedPlans = [current.planID]
        #expect(query(current) == live)
        snapshot.planID = nil
        #expect(query(current).waitingForSave)
        #expect(query(past) == earlier)
        snapshot.storage = .failing
        #expect(!query(current).waitingForSave)
        snapshot.storage = .saved
        snapshot.historyStatus = nil
        #expect(!query(current).waitingForSave)
        #expect(query(current) != live)
    }

    @MainActor
    @Test func aFailedReadKeepsTheLiveCountOnlyForItsOwnPlanAndDay() async {
        let loader = HistoryLoader()
        let request = HistoryPosition().request(plan: sample.plan, now: sample.now, calendar: sample.utc)
        loader.observe(sample.snapshot, for: request.planID, at: sample.now)
        var away = sample.snapshot
        away.planID = nil
        let query = loader.query(request, reachable: true, snapshot: away, now: sample.now, retry: 0)
        await loader.load(query) { .failure(.unreachable) }
        #expect(loader.liveSnapshot(for: request.planID, now: sample.now, calendar: sample.utc) == sample.snapshot)
        #expect(loader.liveSnapshot(for: UUID(), now: sample.now, calendar: sample.utc) == nil)
        #expect(loader.liveSnapshot(for: request.planID, now: sample.now + 86400, calendar: sample.utc) == nil)
    }

    private var today: HistoryRequest {
        HistoryRequest(planID: sample.planID, from: sample.at("00:00"), to: day("2026-12-02", sample.utc))
    }

    private func saved(_ megabytes: Bytes) -> UsageHistory {
        let hour = HourUsage(
            start: sample.at("14:00"), totals: UsageTotals(bytesIn: megabytes * .megabyte, bytesOut: 0))
        return UsageHistory(
            hours: [hour], apps: [AppUsage(app: sample.safari, totals: hour.totals)], firstHour: hour.start)
    }

    @MainActor
    @Test func anOlderExtensionOrAFailedWriteCanReturnHoursBehindTheLastSnapshot() async {
        for failing in [false, true] {
            let loader = HistoryLoader()
            loader.observe(sample.snapshot, for: sample.planID, at: sample.now)
            var away = sample.snapshot
            away.planID = nil
            if failing {
                away.historyStatus = HistoryStatus()
                away.historyStatus?.unsavedPlans = [sample.planID]
                away.storage = .failing
            } else {
                away.serviceVersion = 2
            }
            let query = loader.query(today, reachable: true, snapshot: away, now: sample.now, retry: 0)
            #expect(query.refreshDelay(firstRead: true, now: sample.now) == .seconds(6))
            #expect(query.refreshDelay(firstRead: false, now: sample.now) == .seconds(60))
            await loader.load(query, calendar: sample.utc) { .success(saved(400)) }
            #expect(loader.liveSnapshot(for: sample.planID, now: sample.now, calendar: sample.utc) == sample.snapshot)
            await loader.load(query, calendar: sample.utc) { .success(saved(620)) }
            #expect(loader.liveSnapshot(for: sample.planID, now: sample.now, calendar: sample.utc) == nil)
        }
    }

    @MainActor
    @Test func anOpenDayFollowsItsLastWriteAcrossMidnight() async {
        let loader = HistoryLoader()
        loader.waitForFinalWrite = {}
        var away = sample.snapshot
        away.planID = nil
        away.historyStatus = HistoryStatus()
        away.historyStatus?.unsavedPlans = [sample.planID]
        func query(_ time: Date) -> HistoryQuery {
            loader.query(today, reachable: true, snapshot: away, now: time, retry: 0)
        }
        let leaving = query(today.to - 1)
        await loader.load(leaving) { .success(saved(400)) }
        let afterMidnight = query(today.to + 1)
        #expect(afterMidnight.waitingForSave)
        away.historyStatus?.unsavedPlans = []
        let finished = query(today.to + 3)
        #expect(finished != afterMidnight)
        await loader.load(finished) { .success(saved(620)) }
        #expect(loader.state(for: today) == .loaded(saved(620)))
        away.historyStatus?.unsavedPlans = [sample.planID]
        #expect(query(today.to + 60) == finished)
    }

    @MainActor
    @Test func readableHoursCannotConfirmAFailedWriteAtMidnight() async {
        let loader = HistoryLoader()
        loader.waitForFinalWrite = {}
        var snapshot = sample.snapshot
        snapshot.historyStatus = HistoryStatus()
        snapshot.historyStatus?.unsavedPlans = [sample.planID]
        func query(_ time: Date) -> HistoryQuery {
            loader.query(today, reachable: true, snapshot: snapshot, now: time, retry: 0)
        }
        await loader.load(query(today.to - 1)) { .success(saved(400)) }
        snapshot.planID = nil
        snapshot.storage = .failing
        let failed = query(today.to + 1)
        await loader.load(failed) { .success(saved(400)) }
        snapshot.storage = .saved
        snapshot.historyStatus?.unsavedPlans = []
        let recovered = query(today.to + 10)
        #expect(recovered != failed)
        if recovered != failed {
            await loader.load(recovered) { .success(saved(620)) }
        }
        #expect(loader.state(for: today) == .loaded(saved(620)))
    }

    @MainActor
    @Test func endingADayWaitsForTheLastWriteAndRetriesATimeout() async {
        for stillLive in [false, true] {
            let loader = HistoryLoader()
            var waits = 0
            loader.waitForFinalWrite = { waits += 1 }
            var snapshot = sample.snapshot
            if !stillLive { snapshot.planID = nil }
            let before = loader.query(today, reachable: true, snapshot: snapshot, now: today.to - 1, retry: 0)
            await loader.load(before) { .success(saved(400)) }
            let after = loader.query(today, reachable: true, snapshot: snapshot, now: today.to + 1, retry: 0)
            var reads = 0
            await loader.load(after) {
                reads += 1
                #expect(waits == reads)
                return reads == 1 ? .failure(.unreachable) : .success(saved(620))
            }
            #expect(reads == 2)
            #expect(loader.state(for: today) == .loaded(saved(620)))
        }
    }

    @MainActor
    @Test func aDayThatFailsTwiceOffersRetryAndStopsReading() async {
        let loader = HistoryLoader()
        loader.waitForFinalWrite = {}
        let before = loader.query(today, reachable: true, snapshot: sample.snapshot, now: today.to - 1, retry: 0)
        await loader.load(before) { .success(saved(400)) }
        let after = loader.query(today, reachable: true, snapshot: sample.snapshot, now: today.to, retry: 0)
        var reads = 0
        await loader.load(after) {
            reads += 1
            return .failure(.unreachable)
        }
        #expect(reads == 2)
        #expect(loader.state(for: today) == .failed(.unreachable))
        #expect(after.refreshDelay(firstRead: true, now: today.to) == nil)
        loader.waitForFinalWrite = { Issue.record("The manual retry should read immediately") }
        let retry = loader.query(today, reachable: true, snapshot: sample.snapshot, now: today.to + 30, retry: 1)
        await loader.load(retry) { .success(saved(620)) }
        #expect(loader.state(for: today) == .loaded(saved(620)))
    }

    @MainActor
    @Test func changingTheSelectionWhileWaitingCancelsTheFinalRead() async {
        let loader = HistoryLoader()
        let before = loader.query(today, reachable: true, snapshot: sample.snapshot, now: today.to - 1, retry: 0)
        await loader.load(before) { .success(saved(400)) }
        let after = loader.query(today, reachable: true, snapshot: sample.snapshot, now: today.to, retry: 0)
        let next = HistoryRequest(planID: UUID(), from: today.from, to: today.to)
        let selected = loader.query(next, reachable: true, snapshot: sample.snapshot, now: today.to, retry: 0)
        loader.waitForFinalWrite = { [weak loader] in
            await loader?.load(selected) { .success(self.saved(300)) }
        }
        await loader.load(after) {
            Issue.record("The old selection must not read after the user changes plans")
            return .success(saved(620))
        }
        #expect(loader.state(for: next) == .loaded(saved(300)))
    }

    @MainActor
    @Test func anUpdatedDayInvalidatesAContradictoryPeriodWhenTheNextReadFails() async {
        let loader = HistoryLoader()
        let period = HistoryPosition().request(plan: sample.plan, now: sample.now, calendar: sample.utc)
        var snapshot = sample.snapshot
        func query(_ request: HistoryRequest) -> HistoryQuery {
            loader.query(request, reachable: true, snapshot: snapshot, now: sample.now, retry: 0)
        }
        await loader.load(query(period)) { .success(saved(400)) }
        await loader.load(query(today)) { .success(saved(400)) }
        #expect(loader.state(for: period) == .loaded(saved(400)))
        snapshot.planID = nil
        snapshot.historyStatus = HistoryStatus()
        await loader.load(query(today)) { .success(saved(620)) }
        await loader.load(query(period)) { .failure(.unreachable) }
        #expect(loader.state(for: period) == .failed(.unreachable))
        #expect(loader.state(for: today) == .loaded(saved(620)))
    }
}
