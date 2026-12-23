import LeashCore

extension HistoryLoader {
    /// Reads the saved hours of a query, then again for as long as they can change and the window is in front.
    /// A window in the background keeps the hours it has, and reads them once when it has none.
    func follow(_ query: HistoryQuery, control: FilterControl, inFront: Bool) async {
        guard query.reachable != nil, inFront || state(for: query.request) == .loading else { return }
        var firstRead = true
        repeat {
            await load(query) {
                guard query.reachable == true else { return .failure(.unreachable) }
                return await control.history(query.request)
            }
            guard inFront, let delay = query.refreshDelay(firstRead: firstRead, now: control.now) else { return }
            firstRead = false
            do { try await Task.sleep(for: delay) } catch { return }
        } while !Task.isCancelled
    }
}

/// What a view that follows a query starts over for.
struct HistoryReading: Equatable {
    let query: HistoryQuery
    let inFront: Bool
}
