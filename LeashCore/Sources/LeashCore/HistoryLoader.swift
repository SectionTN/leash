import Foundation
import Observation

/// The inputs that change which saved hours History needs.
public struct HistoryQuery: Equatable, Sendable {
    fileprivate enum Source: Equatable {
        case past, live, saving
        case saved(UUID?)
    }

    public let request: HistoryRequest
    public let reachable: Bool?
    public let supported: Bool?
    public var waitingForSave: Bool { source == .saving }
    fileprivate let source: Source
    private let retry: Int

    fileprivate init(
        _ request: HistoryRequest, reachable: Bool?, snapshot: FilterSnapshot?, now: Date, retry: Int, following: Bool
    ) {
        self.request = request
        self.reachable = reachable
        self.supported = snapshot?.answersHistory
        self.retry = retry
        let current = request.from <= now && now < request.to
        if !current && !following {
            source = .past
        } else if !current, let snapshot, snapshot.storage == .failing,
            let status = snapshot.historyStatus, status.revision(for: request.planID) == nil
        {
            // Yesterday's hours can still be readable while the final write is failing.
            source = .saved(nil)
        } else if snapshot?.planID == request.planID {
            source = current ? .live : .past
        } else if reachable == true, let snapshot, snapshot.answersHistory, snapshot.storage == .saved,
            let status = snapshot.historyStatus
        {
            source = status.revision(for: request.planID).map { current ? .saved($0) : .past } ?? .saving
        } else {
            source = current ? .saved(nil) : .past
        }
    }

    public func refreshDelay(firstRead: Bool, now: Date) -> Duration? {
        guard reachable == true, supported == true, !waitingForSave, request.to > now else { return nil }
        // Older extensions save every five seconds and cannot confirm the final write.
        if firstRead, source == .saved(nil) { return .seconds(6) }
        return .seconds(60)
    }
}

@MainActor @Observable
public final class HistoryLoader {
    public enum State: Equatable, Sendable {
        case loading
        case loaded(UsageHistory)
        case failed(HistoryFailure)
    }

    private var cache: [HistoryRequest: UsageHistory] = [:]
    private var failure: (request: HistoryRequest, reason: HistoryFailure)?
    private var live: (snapshot: FilterSnapshot, time: Date)?
    @ObservationIgnored private var recent: [HistoryRequest] = []
    @ObservationIgnored private var latest = UUID()
    @ObservationIgnored private var following: HistoryRequest?
    @ObservationIgnored var waitForFinalWrite: @MainActor () async throws -> Void = {
        try await Task.sleep(for: .seconds(6))
    }

    public init() {}

    public func query(
        _ request: HistoryRequest, reachable: Bool?, snapshot: FilterSnapshot?, now: Date, retry: Int
    ) -> HistoryQuery {
        HistoryQuery(
            request, reachable: reachable, snapshot: snapshot, now: now, retry: retry, following: following == request)
    }

    /// Keep the last live count until a read includes the bytes from the network switch.
    public func observe(_ snapshot: FilterSnapshot, for planID: UUID, at time: Date) {
        if snapshot.planID == planID { live = (snapshot, time) }
    }

    public func liveSnapshot(for planID: UUID, now: Date, calendar: Calendar) -> FilterSnapshot? {
        guard let live, live.snapshot.planID == planID, calendar.isDate(live.time, inSameDayAs: now) else { return nil }
        return live.snapshot
    }

    public func state(for request: HistoryRequest) -> State {
        if let cached = cache[request] { return .loaded(cached) }
        if let failure, failure.request == request { return .failed(failure.reason) }
        return .loading
    }

    /// A window in the background keeps the hours it has. Without them it reads, also after a failure.
    public func needsRead(_ request: HistoryRequest, inFront: Bool) -> Bool {
        if case .loaded = state(for: request) { return inFront }
        return true
    }

    public func load(
        _ query: HistoryQuery, calendar: Calendar = .leash,
        fetch: @MainActor () async -> Result<UsageHistory, HistoryFailure>
    ) async {
        guard !Task.isCancelled else { return }
        let id = UUID()
        latest = id
        let finishing = query.source == .past && following == query.request
        if !finishing { following = query.source == .past ? nil : query.request }
        guard !query.waitingForSave else { return }
        let request = query.request
        failure = nil
        // Midnight can arrive before the next snapshot or the last write for the open day.
        let wait = finishing && query.reachable == true && query.supported == true
        let attempts = wait ? 2 : 1
        for attempt in 1...attempts {
            if wait {
                do { try await waitForFinalWrite() } catch { return }
                guard !Task.isCancelled, id == latest else { return }
            }
            let result = await fetch()
            guard !Task.isCancelled, id == latest else { return }
            switch result {
            case .success(let data):
                if finishing { following = nil }
                store(data, for: query, calendar: calendar)
                return
            case .failure(let reason):
                guard attempt == attempts else { continue }
                if finishing {
                    if wait { following = nil }
                    recent.removeAll { $0 == request }
                    cache[request] = nil
                }
                failure = (request, reason)
            }
        }
    }

    private func store(_ data: UsageHistory, for query: HistoryQuery, calendar: Calendar) {
        let request = query.request
        removeConflicts(with: data, for: request)
        recent.append(request)
        if recent.count > 4 { cache[recent.removeFirst()] = nil }
        cache[request] = data
        guard case .saved(let revision) = query.source, let live, live.snapshot.planID == request.planID else { return }
        if revision == nil {
            let saved = data.hours.lazy.filter { calendar.isDate($0.start, inSameDayAs: live.time) }
                .reduce(Bytes(0)) { $0.saturatingAdd($1.totals.total) }
            guard saved >= live.snapshot.todayTotal.total else { return }
        }
        self.live = nil
    }

    /// A day and its period can share hours, but their app rankings cannot be combined.
    private func removeConflicts(with data: UsageHistory, for request: HistoryRequest) {
        recent.removeAll { other in
            if other == request { return true }
            guard other.planID == request.planID, let cached = cache[other] else { return false }
            let start = max(other.from, request.from)
            let end = min(other.to, request.to)
            guard start < end else { return false }
            func overlaps(_ hour: HourUsage) -> Bool { hour.start >= start && hour.start < end }
            guard !cached.hours.lazy.filter(overlaps).elementsEqual(data.hours.lazy.filter(overlaps)) else {
                return false
            }
            cache[other] = nil
            return true
        }
    }
}
