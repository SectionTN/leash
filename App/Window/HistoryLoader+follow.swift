import LeashCore

extension HistoryLoader {
    /// Reads the saved hours of a query, then again for as long as they can change.
    func follow(_ query: HistoryQuery, control: FilterControl) async {
        guard query.reachable != nil else { return }
        var firstRead = true
        repeat {
            await load(query) {
                guard query.reachable == true else { return .failure(.unreachable) }
                return await control.history(query.request)
            }
            guard let delay = query.refreshDelay(firstRead: firstRead, now: control.now) else { return }
            firstRead = false
            do { try await Task.sleep(for: delay) } catch { return }
        } while !Task.isCancelled
    }
}
