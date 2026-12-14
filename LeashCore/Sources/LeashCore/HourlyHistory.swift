import Foundation

/// Saved traffic by local hour, without a carrier adjustment or a live estimate.
public struct HourlyHistory: Equatable, Sendable {
    public let hours: [HourUsage]
    private let zone: TimeZone

    public init(request: HistoryRequest, history: UsageHistory, now: Date, calendar: Calendar) {
        zone = calendar.timeZone
        var totals: [Date: UsageTotals] = [:]
        for hour in history.hours where hour.start >= request.from && hour.start < request.to && hour.start <= now {
            let start = Self.rowStart(for: hour.start, before: request.to, now: now, calendar: calendar)
            let previous = totals[start] ?? .zero
            totals[start] = UsageTotals(
                bytesIn: previous.bytesIn.saturatingAdd(max(0, hour.totals.bytesIn)),
                bytesOut: previous.bytesOut.saturatingAdd(max(0, hour.totals.bytesOut)))
        }
        var rows: [HourUsage] = []
        var cursor = request.from
        let end = min(request.to, request.from.addingTimeInterval(UsageReader.longestRange))
        while cursor < end && cursor <= now {
            guard let hour = calendar.usageHour(containing: cursor), hour.end > cursor else { break }
            rows.append(HourUsage(start: hour.start, totals: totals[hour.start] ?? .zero))
            cursor = hour.end
        }
        hours = rows
    }

    private static func rowStart(for saved: Date, before end: Date, now: Date, calendar: Calendar) -> Date {
        guard let hour = calendar.usageHour(containing: saved) else { return saved }
        // Older filters stored a short hour under Foundation's overlapping start time.
        if saved != hour.start, hour.end < end, hour.end <= now,
            calendar.dateInterval(of: .hour, for: hour.end)?.start == saved
        {
            return hour.end
        }
        return hour.start
    }

    /// Select by timestamp, then move by rows so the arrow keys visit even a short hour.
    public func nearest(to date: Date, offsetBy steps: Int = 0) -> HourUsage? {
        guard !hours.isEmpty else { return nil }
        var lower = 0
        var upper = hours.count - 1
        while lower < upper {
            let middle = (lower + upper) / 2
            if hours[middle].start < date {
                lower = middle + 1
            } else {
                upper = middle
            }
        }
        var index = lower
        if index > 0, date.timeIntervalSince(hours[index - 1].start) < hours[index].start.timeIntervalSince(date) {
            index -= 1
        }
        let limit = steps < 0 ? 0 : hours.count - 1
        return hours[hours.index(index, offsetBy: steps, limitedBy: limit) ?? limit]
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
