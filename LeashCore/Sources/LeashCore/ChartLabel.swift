import Foundation

/// A date or a time under a bar of a chart.
public struct ChartLabel: Equatable, Sendable {
    public let index: Int
    public let text: String
    public let isToday: Bool

    init(index: Int, text: String, isToday: Bool = false) {
        self.index = index
        self.text = text
        self.isToday = isToday
    }
}

extension PlanHistory {
    /// The dates under the days, the ones that matter most first: today, both ends, then one in a few.
    public func labels(slot: Double, wording: Wording) -> [ChartLabel] {
        let last = days.count + daysToCome - 1
        let today = days.lastIndex(where: \.isToday)
        var labels = today.map { [ChartLabel(index: $0, text: "Today", isToday: true)] } ?? []
        if today != 0, let first = days.first { labels.append(ChartLabel(index: 0, text: wording.day(first.day))) }
        if last > 0, today != last { labels.append(ChartLabel(index: last, text: wording.day(lastDay))) }
        // A date takes about 45 points. Days that have no room each are named by the week.
        let step = [1, 7, 14, 28, 56, 91].first { Double($0) * slot >= 64 } ?? 91
        for index in stride(from: step, to: days.count, by: step) where index != today && index != last {
            labels.append(ChartLabel(index: index, text: wording.day(days[index].day)))
        }
        return labels
    }
}

extension PlanHistory {
    /// The times under the hours of a period of one day, with the hours it has. Nil for a longer one.
    public func times(calendar: Calendar, wording: Wording) -> (labels: [ChartLabel], hours: Int)? {
        guard days.count + daysToCome == 1, let day = days.first?.day else { return nil }
        let none = UsageHistory(hours: [], apps: [], firstHour: nil)
        let hours = DayHistory(
            day: day, plan: plan, history: none, snapshot: nil, now: day.start(in: calendar), calendar: calendar)
        return (hours.labels(calendar: calendar, wording: wording), hours.hours.count)
    }
}

extension DayHistory {
    /// Every sixth hour of the clock, wherever a clock change puts it.
    public func labels(calendar: Calendar, wording: Wording) -> [ChartLabel] {
        [0, 6, 12, 18].compactMap { hour in
            hours.firstIndex { calendar.component(.hour, from: $0.start) == hour }
                .map { ChartLabel(index: $0, text: wording.time(hours[$0].start)) }
        }
    }
}
