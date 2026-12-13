import Foundation
import Observation

/// A carrier edit needs a fresh count, so a failed read clears any earlier result.
@MainActor @Observable
public final class PeriodLoader {
    public enum State: Equatable, Sendable {
        case loading
        case loaded(SavedPeriod)
        case failed
    }

    private var result: (query: PeriodQuery, state: State)?
    @ObservationIgnored private var latest = UUID()

    public init() {}

    public func state(for source: PeriodSource) -> State {
        guard case .history(let query) = source, let result, result.query == query else { return .loading }
        return result.state
    }

    public func load(
        _ source: PeriodSource, fetch: @MainActor (HistoryRequest) async -> Result<UsageHistory, HistoryFailure>
    ) async {
        guard !Task.isCancelled else { return }
        let id = UUID()
        latest = id
        result = nil
        guard case .history(let query) = source else { return }
        let response = await fetch(query.request)
        guard !Task.isCancelled, latest == id else { return }
        switch response {
        case .success(let history): result = (query, .loaded(query.read(history)))
        case .failure: result = (query, .failed)
        }
    }
}
