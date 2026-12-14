import Foundation
import Synchronization

public enum UsageReaderError: Error, Equatable {
    /// The range is empty, backwards, or longer than the store keeps.
    case badRange
    /// There is no file to read.
    case unavailable
}

/// Reads saved usage on its own query-only connection, so a request never waits on the archive's lock.
public final class UsageReader: Sendable {
    /// A clock change can repeat two hours within the retention period, as at Troll Station.
    static let longestRange = Double(UsageLedger.retentionDays) * 86_400 + 2 * 3_600

    private let url: URL?
    /// Opened on the first request and dropped after any error, so the next request opens it again.
    private let store = Mutex<UsageStore?>(nil)

    public init(url: URL?) {
        self.url = url
    }

    /// The plan's hours and apps in the request's range, as last flushed.
    public func history(_ request: HistoryRequest) throws -> UsageHistory {
        let span = request.to.timeIntervalSince(request.from)
        guard span > 0, span <= Self.longestRange else { throw UsageReaderError.badRange }
        guard let url else { throw UsageReaderError.unavailable }
        return try store.withLock { store in
            do {
                let open = try store ?? UsageStore(readingAt: url)
                store = open
                return try open.reading {
                    let perApp = try open.perApp(planID: request.planID, from: request.from, to: request.to)
                    return UsageHistory(
                        hours: try open.hourly(planID: request.planID, from: request.from, to: request.to),
                        apps: perApp.map { AppUsage(app: $0.key, totals: $0.value) }.sorted(by: Self.largestFirst),
                        firstHour: try open.firstHour(planID: request.planID))
                }
            } catch {
                store = nil
                throw error
            }
        }
    }

    private static func largestFirst(_ lhs: AppUsage, _ rhs: AppUsage) -> Bool {
        if lhs.totals.total != rhs.totals.total { return lhs.totals.total > rhs.totals.total }
        return String(describing: lhs.app) < String(describing: rhs.app)
    }
}
