import Foundation

/// Saved traffic by local hour, without a carrier adjustment or a live estimate.
public struct HourlyHistory: Equatable, Sendable {
    public let hours: [HourUsage]
    private let zone: TimeZone

    public init(request: HistoryRequest, history: UsageHistory, now: Date, calendar: Calendar) {
        zone = calendar.timeZone
        var totals: [Date: UsageTotals] = [:]
        for hour in history.hours where hour.start >= request.from && hour.start < request.to && hour.start <= now {
            let start = calendar.dateInterval(of: .hour, for: hour.start)?.start ?? hour.start
            let previous = totals[start] ?? .zero
            totals[start] = UsageTotals(
                bytesIn: previous.bytesIn.saturatingAdd(max(0, hour.totals.bytesIn)),
                bytesOut: previous.bytesOut.saturatingAdd(max(0, hour.totals.bytesOut)))
        }
        var rows: [HourUsage] = []
        var cursor = request.from
        while cursor < request.to && cursor <= now && rows.count < UsageLedger.retentionDays * 24 + 1 {
            guard let hour = calendar.dateInterval(of: .hour, for: cursor), hour.end > cursor else { break }
            rows.append(HourUsage(start: hour.start, totals: totals[hour.start] ?? .zero))
            cursor = hour.end
        }
        hours = rows
    }

    public func nearest(to date: Date) -> HourUsage? {
        guard let first = hours.first else { return nil }
        let index = (date.timeIntervalSince(first.start) / 3600).rounded()
        return hours[Int(min(Double(hours.count - 1), max(0, index)))]
    }

    /// The offset keeps the two appearances of a repeated hour distinct.
    public var csv: String {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = zone
        formatter.formatOptions = [.withInternetDateTime]
        var text = "Hour,Download bytes,Upload bytes,Total bytes\r\n"
        for hour in hours {
            let bytes = hour.totals
            text += "\(formatter.string(from: hour.start)),\(bytes.bytesIn),\(bytes.bytesOut),\(bytes.total)\r\n"
        }
        return text
    }
}
