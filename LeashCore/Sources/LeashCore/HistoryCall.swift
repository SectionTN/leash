import Foundation

/// Why the app has no history to show.
public enum HistoryFailure: Error, Equatable, Sendable {
    /// The extension is older than the history call, so the call is never sent.
    case unsupported
    /// No snapshot arrived yet, or the call failed or timed out.
    case unreachable
    /// The extension answered with its reason.
    case refused(String)

    /// Why a request can't be sent to the extension that gave `snapshot`. Nil when it can.
    public static func beforeSending(to snapshot: FilterSnapshot?) -> HistoryFailure? {
        guard let snapshot else { return .unreachable }
        return snapshot.answersHistory ? nil : .unsupported
    }
}

extension HistoryRequest {
    /// The last `days` days of a plan, today included. Nil for a count that isn't a span of days.
    public static func lastDays(_ days: Int, planID: UUID, now: Date, calendar: Calendar) -> HistoryRequest? {
        guard (1...100_000).contains(days) else { return nil }
        let today = calendar.startOfDay(for: now)
        guard let from = calendar.date(byAdding: .day, value: 1 - days, to: today),
            let to = calendar.date(byAdding: .day, value: 1, to: today)
        else { return nil }
        return HistoryRequest(planID: planID, from: from, to: to)
    }
}

/// What the extension replies to a history request: the history as JSON, or why it was refused.
public struct HistoryAnswer: Equatable, Sendable {
    /// A real request is under 200 bytes, so a longer one is refused before it is decoded.
    public static let longestRequest = 4_096

    public let history: Data?
    public let refusal: String?

    init(history: Data?, refusal: String?) {
        self.history = history
        self.refusal = refusal
    }

    /// Decodes the request, reads with `read` and encodes what it gives. Every failure becomes a refusal.
    public init(to request: Data, reading read: (HistoryRequest) throws -> UsageHistory) {
        guard request.count <= Self.longestRequest else {
            self.init(history: nil, refusal: "the request is too long")
            return
        }
        guard let decoded = try? JSONDecoder.leash.decode(HistoryRequest.self, from: request) else {
            self.init(history: nil, refusal: "the request doesn't decode")
            return
        }
        do {
            self.init(history: try JSONEncoder.leash.encode(try read(decoded)), refusal: nil)
        } catch {
            self.init(history: nil, refusal: Self.reason(for: error))
        }
    }

    private static func reason(for error: any Error) -> String {
        switch error {
        case UsageReaderError.badRange: "the range is empty or longer than Leash keeps"
        case UsageReaderError.unavailable: "there is no usage store"
        case UsageStoreError.noSchema: "the usage store has no usage table"
        case UsageStoreError.newerSchema: "the usage store was written by a newer Leash"
        case UsageStoreError.sqlite(let code, let message): "the usage store can't be read: \(message) (\(code))"
        default: "history couldn't be read"
        }
    }
}
