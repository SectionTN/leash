import Foundation

/// The saved hours of a period as one line, each hour at its place in its day.
public struct HourLine: Equatable, Sendable {
    public struct Point: Equatable, Sendable {
        public let hour: HourUsage
        /// The days from the start of the chart to the middle of the hour.
        public let place: Double
    }

    public let points: [Point]
    /// The first point of today, nil when today isn't in the period.
    public let today: Int?
    /// The hour with the most data.
    public let most: Bytes

    public init(_ history: HourlyHistory, now: Date, calendar: Calendar) {
        var points: [Point] = []
        points.reserveCapacity(history.hours.count)
        var day: DateInterval?
        var index = -1.0
        for (row, hour) in history.hours.enumerated() {
            if day.map({ hour.start >= $0.end }) ?? true {
                day = calendar.dateInterval(of: .day, for: hour.start)
                index += 1
            }
            guard let day, day.duration > 0 else { continue }
            let next = row + 1 < history.hours.count ? history.hours[row + 1].start : hour.start + 3600
            let middle = hour.start.timeIntervalSince(day.start) + min(3600, next.timeIntervalSince(hour.start)) / 2
            points.append(Point(hour: hour, place: index + min(1, middle / day.duration)))
        }
        self.points = points
        let start = calendar.startOfDay(for: now)
        today = points.last.flatMap { $0.hour.start >= start ? points.firstIndex { $0.hour.start >= start } : nil }
        most = points.map(\.hour.totals.total).max() ?? 0
    }

    public func nearest(to place: Double) -> Int? {
        guard !points.isEmpty else { return nil }
        let next = first(from: place)
        guard next < points.count else { return points.count - 1 }
        return next > 0 && place - points[next - 1].place < points[next].place - place ? next - 1 : next
    }

    /// The hour with the most data between two places, 0 without an hour there.
    func most(in places: ClosedRange<Double>) -> Bytes {
        var most: Bytes = 0
        for point in points[first(from: places.lowerBound)...] {
            if point.place > places.upperBound { break }
            most = max(most, point.hour.totals.total)
        }
        return most
    }

    /// The first point at or after `place`, found by halves since a year holds 8,760 of them.
    private func first(from place: Double) -> Int {
        var lower = 0
        var upper = points.count
        while lower < upper {
            let middle = (lower + upper) / 2
            if points[middle].place < place { lower = middle + 1 } else { upper = middle }
        }
        return lower
    }
}
