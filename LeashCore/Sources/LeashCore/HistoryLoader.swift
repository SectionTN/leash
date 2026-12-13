import Foundation
import Observation

@MainActor @Observable
public final class HistoryLoader {
    public enum State: Equatable, Sendable {
        case loading
        case loaded(UsageHistory)
        case failed(HistoryFailure)
    }

    private var cache: [HistoryRequest: UsageHistory] = [:]
    private var failure: (request: HistoryRequest, reason: HistoryFailure)?
    @ObservationIgnored private var recent: [HistoryRequest] = []
    @ObservationIgnored private var latest = UUID()

    public init() {}

    public func state(for request: HistoryRequest) -> State {
        if let cached = cache[request] { return .loaded(cached) }
        if let failure, failure.request == request { return .failed(failure.reason) }
        return .loading
    }

    public func load(
        _ request: HistoryRequest, fetch: @MainActor () async -> Result<UsageHistory, HistoryFailure>
    ) async {
        guard !Task.isCancelled else { return }
        let id = UUID()
        latest = id
        failure = nil
        let result = await fetch()
        guard !Task.isCancelled, id == latest else { return }
        switch result {
        case .success(let data):
            recent.removeAll { $0 == request }
            recent.append(request)
            if recent.count > 4 { cache[recent.removeFirst()] = nil }
            cache[request] = data
        case .failure(let reason):
            failure = (request, reason)
        }
    }
}
