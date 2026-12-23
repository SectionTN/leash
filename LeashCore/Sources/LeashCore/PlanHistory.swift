import Foundation

extension Plan {
    /// The period before `period`. Nil for the plan's first period.
    public func period(before period: PlanPeriod, calendar: Calendar) -> PlanPeriod? {
        guard let dayBefore = calendar.date(byAdding: .day, value: -1, to: period.start) else { return nil }
        let previous = self.period(containing: dayBefore, calendar: calendar)
        return previous.start < period.start ? previous : nil
    }
}

/// One bar of a period's chart.
public struct DayUsage: Equatable, Sendable, Identifiable {
    public var day: CalendarDay
    public var bytes: Bytes
    public var isToday: Bool

    public var id: CalendarDay { day }

    public init(day: CalendarDay, bytes: Bytes, isToday: Bool) {
        self.day = day
        self.bytes = bytes
        self.isToday = isToday
    }
}

/// One row of a ranking: an app, or the Apple basics and Other as macOS.
public struct RankLine: Equatable, Sendable, Identifiable {
    public enum Item: Hashable, Sendable {
        case app(AppKey)
        case macOS
    }

    public var item: Item
    public var bytes: Bytes
    /// The bar's length from 0 to 1, against the largest row.
    public var fraction: Double

    public var id: Item { item }

    public init(item: Item, bytes: Bytes, fraction: Double) {
        self.item = item
        self.bytes = bytes
        self.fraction = fraction
    }

    /// The app's name, or "macOS".
    public func title(name: (AppKey) -> String) -> String {
        switch item {
        case .app(let app): name(app)
        case .macOS: "macOS"
        }
    }
}

/// The apps that used the most, largest first, and what the others used together.
public struct Ranking: Equatable, Sendable {
    /// At most six rows, with macOS always among them when it used data.
    public let rows: [RankLine]
    private let others: Int
    private let othersBytes: Bytes

    /// Apps with no bytes are left out.
    init(_ apps: [(AppKey, Bytes)]) {
        let perApp = Dictionary(apps.map { ($0, max(0, $1)) }, uniquingKeysWith: { $0.saturatingAdd($1) })
        let system = AppleBasics.essentials.union([.other])
        let named = perApp.filter { !system.contains($0.key) && $0.value > 0 }.sorted {
            $0.value != $1.value ? $0.value > $1.value : String(describing: $0.key) < String(describing: $1.key)
        }
        let macOS = perApp.filter { system.contains($0.key) }.values.reduce(Bytes(0)) { $0.saturatingAdd($1) }
        let shown = named.prefix(macOS > 0 ? 5 : 6)
        var items = shown.map { (item: RankLine.Item.app($0.key), bytes: $0.value) }
        if macOS > 0 { items.insert((.macOS, macOS), at: items.firstIndex { $0.bytes < macOS } ?? items.count) }
        let largest = Double(max(1, items.first?.bytes ?? 1))
        rows = items.map { RankLine(item: $0.item, bytes: $0.bytes, fraction: Double($0.bytes) / largest) }
        let rest = named.dropFirst(shown.count)
        others = rest.count
        othersBytes = rest.reduce(Bytes(0)) { $0.saturatingAdd($1.value) }
    }

    /// "12 more apps used 1.2 GB". Nil when the rows hold every app.
    public func restLine(_ wording: Wording) -> String? {
        guard others > 0 else { return nil }
        return "\(others == 1 ? "1 more app" : "\(others) more apps") used \(wording.bytes(othersBytes))"
    }
}

/// A plan's period as History shows it: a bar per day, the total, the pace and the apps that used the most.
public struct PlanHistory: Equatable, Sendable {
    public let plan: Plan
    public let period: PlanPeriod
    /// From the period's first day to today, or to its last day once it is over. Days without data are zero.
    public let days: [DayUsage]
    public let firstDay: CalendarDay
    public let lastDay: CalendarDay
    /// The days of the period after today, which have no bar yet.
    public var daysToCome: Int { max(0, plan.periodDays - days.count) }
    /// Where the dog rests: on today, or on the day with the most data once the period is over.
    public var restingDay: Int {
        if let today = days.lastIndex(where: \.isToday) { return today }
        let most = days.map(\.bytes).max() ?? 0
        return days.firstIndex { $0.bytes == most } ?? 0
    }
    /// The plan's size spread evenly over its days.
    public let evenPace: Bytes
    /// What the total line shows. It can differ from the bars, since a correction has no day.
    public let used: Bytes
    public let isCurrent: Bool
    /// An earlier period exists and something was saved before this one.
    public let canGoBack: Bool
    /// No saved hours, live usage or carrier figure to show.
    public let isEmpty: Bool
    public let ranking: Ranking
    /// The plan's correction when the total includes it.
    private let correction: Bytes?
    let daysLeft: Int
    /// A past period outside this year names its years, so two periods never read the same.
    let showsYear: Bool

    /// Today's bar and the total come from `snapshot` while the Mac is on this plan, else from the saved hours.
    public init(
        plan: Plan, period: PlanPeriod, history: UsageHistory, snapshot: FilterSnapshot?, now: Date,
        calendar: Calendar
    ) {
        let today = CalendarDay(now, calendar: calendar)
        let firstDay = CalendarDay(period.start, calendar: calendar)
        let lastDay = CalendarDay(period.end, calendar: calendar).adding(-1)
        let isCurrent = plan.period(containing: now, calendar: calendar) == period
        let live = isCurrent && snapshot?.planID == plan.id ? snapshot : nil

        var perDay: [CalendarDay: Bytes] = [:]
        // The live count includes today even when the plan starts later.
        let firstShown = isCurrent && today.isBefore(firstDay) ? today : firstDay
        let from = firstShown.start(in: calendar)
        // A year holds 8,760 hours, so the calendar is asked once a day and not once an hour.
        var day = firstShown
        var dayHours = from..<from
        for hour in history.hours where hour.start >= from && hour.start < period.end {
            if !dayHours.contains(hour.start), let next = calendar.dateInterval(of: .day, for: hour.start) {
                day = CalendarDay(hour.start, calendar: calendar)
                dayHours = next.start..<next.end
            }
            perDay[day, default: 0] = perDay[day, default: 0].saturatingAdd(max(0, hour.totals.total))
        }
        if let live { perDay[today] = max(0, live.todayTotal.total) }
        let shownThrough = isCurrent && today.isBefore(lastDay) ? today : lastDay
        var days: [DayUsage] = []
        for offset in 0..<plan.periodDays {
            let day = firstShown.adding(offset)
            if shownThrough.isBefore(day) { break }
            days.append(DayUsage(day: day, bytes: perDay[day] ?? 0, isToday: isCurrent && day == today))
        }

        if isCurrent {
            let counted: Bytes
            let adjusted: Bytes
            if let current = live?.period, current.start == firstDay {
                counted = max(0, current.countedBeforeToday)
                adjusted = max(0, current.usedBeforeToday)
            } else {
                counted = days.lazy.filter { !$0.isToday }.reduce(Bytes(0)) { $0.saturatingAdd($1.bytes) }
                adjusted = plan.usedBeforeToday(counted: counted, start: firstDay)
            }
            correction = adjusted == counted ? nil : adjusted - counted
            used = adjusted.saturatingAdd(perDay[today] ?? 0)
        } else {
            used = perDay.values.reduce(Bytes(0)) { $0.saturatingAdd($1) }
            correction = nil
        }

        self.plan = plan
        self.period = period
        self.days = days
        self.firstDay = firstDay
        self.lastDay = lastDay
        evenPace = max(0, plan.size) / Bytes(plan.periodDays)
        self.isCurrent = isCurrent
        canGoBack =
            plan.period(before: period, calendar: calendar) != nil
            && history.firstHour.map { $0 < period.start } == true
        isEmpty = history.firstHour == nil && used == 0 && days.allSatisfy { $0.bytes == 0 }
        ranking = Ranking(history.apps.map { ($0.app, $0.totals.total) })
        daysLeft = plan.daysLeft(on: now, calendar: calendar)
        showsYear = !isCurrent && (firstDay.year != today.year || lastDay.year != today.year)
    }

    /// "14 Nov to 13 Dec", the period's first and last day.
    public func title(_ wording: Wording) -> String {
        wording.range(from: firstDay, through: lastDay, withYear: showsYear)
    }

    public var rankingTitle: String { "Top apps this period" }

    /// "1 GB a day", over the dashed line. Rounded down like the plan's daily amount.
    public func paceLabel(_ wording: Wording) -> String { "\(wording.bytes(evenPace, rounding: .down)) a day" }

    /// Explain the target without relying on the chart's colors.
    public func paceLine(_ wording: Wording) -> String {
        let pace = "The dashed line marks \(paceLabel(wording))"
        guard let today = days.last, today.isToday else { return pace }
        return pace + " · \(wording.bytes(today.bytes)) today"
    }

    /// Why the total and the bars differ. Nil without a correction in this period.
    public func correctionLine(_ wording: Wording) -> String? {
        guard let correction else { return nil }
        let amount = wording.bytes(Bytes(clamping: correction.magnitude))
        return correction > 0
            ? "Includes \(amount) you added to match your carrier." : "Leaves out \(amount) to match your carrier."
    }

    /// The chart as one VoiceOver sentence, with units in full.
    public func accessibilitySummary(_ wording: Wording) -> String {
        guard let first = days.first?.day, let last = days.last?.day else { return "Data used per day." }
        let from = wording.dayInFull(first, withYear: showsYear)
        let range = first == last ? from : "\(from) to \(wording.dayInFull(last, withYear: showsYear))"
        return "Data used per day, \(range). " + wording.spread(days.map(\.bytes), per: "a day")
    }
}

/// One day of a plan as History shows it once a bar is opened: a bar per hour and the apps that used the most.
public struct DayHistory: Equatable, Sendable {
    public let day: CalendarDay
    public let isToday: Bool
    /// Every local hour of the day in order, including short and repeated hours.
    public let hours: [HourUsage]
    public let used: Bytes
    public let ranking: Ranking
    /// The hour with the most data, nil on a day without any.
    public var busiest: Int? {
        let most = hours.map(\.totals.total).max() ?? 0
        return most > 0 ? hours.firstIndex { $0.totals.total == most } : nil
    }

    /// Today's total and ranking come from `snapshot` while the Mac is on this plan, else from what was saved.
    public init(
        day: CalendarDay, plan: Plan, history: UsageHistory, snapshot: FilterSnapshot?, now: Date, calendar: Calendar
    ) {
        let start = day.start(in: calendar)
        let end = day.adding(1).start(in: calendar)
        let request = HistoryRequest(planID: plan.id, from: start, to: end)

        self.day = day
        isToday = day == CalendarDay(now, calendar: calendar)
        hours = HourlyHistory(request: request, history: history, now: end, calendar: calendar).hours
        if isToday, let snapshot, snapshot.planID == plan.id {
            used = max(0, snapshot.todayTotal.total)
            ranking = Ranking(snapshot.apps.map { ($0.app, $0.today.total) })
        } else {
            used = hours.reduce(Bytes(0)) { $0.saturatingAdd($1.totals.total) }
            ranking = Ranking(history.apps.map { ($0.app, $0.totals.total) })
        }
    }

    /// "28 Nov"
    public func title(_ wording: Wording) -> String {
        wording.day(day)
    }

    /// "Top apps on 28 Nov"
    public func rankingTitle(_ wording: Wording) -> String {
        "Top apps on \(title(wording))"
    }

    /// The chart as one VoiceOver sentence, with units in full.
    public func accessibilitySummary(_ wording: Wording) -> String {
        "Data used per hour on \(wording.dayInFull(day)). " + wording.spread(hours.map(\.totals.total), per: "an hour")
    }
}

extension Wording {
    /// A day and its month in full, such as 14 November, as VoiceOver reads a chart.
    public func dayInFull(_ day: CalendarDay) -> String {
        dayInFull(day, withYear: false)
    }

    /// "14 Nov to 13 Dec". Never a range format style, which writes a dash.
    public func range(from first: CalendarDay, through last: CalendarDay) -> String {
        range(from: first, through: last, withYear: false)
    }

    func range(from first: CalendarDay, through last: CalendarDay, withYear: Bool) -> String {
        withYear
            ? "\(written(first, month: .abbreviated, year: true)) to \(written(last, month: .abbreviated, year: true))"
            : "\(day(first)) to \(day(last))"
    }

    func dayInFull(_ day: CalendarDay, withYear: Bool) -> String {
        written(day, month: .wide, year: withYear)
    }

    /// "Between 0 megabytes and 300 megabytes an hour.", or one figure when every value reads the same.
    func spread(_ values: [Bytes], per unit: String) -> String {
        let voice = forVoiceOver
        let low = voice.bytes(values.min() ?? 0)
        let high = voice.bytes(values.max() ?? 0)
        return low == high ? "\(low) \(unit)." : "Between \(low) and \(high) \(unit)."
    }

    private func written(_ day: CalendarDay, month: Date.FormatStyle.Symbol.Month, year: Bool) -> String {
        var shown = locale.calendar
        shown.timeZone = timeZone
        let style = Date.FormatStyle(locale: locale, calendar: shown, timeZone: timeZone).day().month(month)
        return day.start(in: calendar).formatted(year ? style.year() : style)
    }
}

extension CalendarDay {
    /// The day `count` days later, counted in GMT so a clock change can't skip or repeat one.
    fileprivate func adding(_ count: Int) -> CalendarDay {
        var gmt = Calendar(identifier: .gregorian)
        gmt.timeZone = .gmt
        let start = start(in: gmt)
        return CalendarDay(gmt.date(byAdding: .day, value: count, to: start) ?? start, calendar: gmt)
    }

    fileprivate func isBefore(_ other: CalendarDay) -> Bool {
        (year, month, day) < (other.year, other.month, other.day)
    }
}
