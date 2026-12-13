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

/// One row of a ranking: an app, the Apple basics and Other as macOS, or the apps past the first five together.
public struct RankLine: Equatable, Sendable, Identifiable {
    public enum Item: Hashable, Sendable {
        case app(AppKey)
        case macOS
        /// How many apps the row sums.
        case more(Int)
    }

    /// How many apps a ranking names before macOS and the rest.
    public static let shownApps = 5

    public var item: Item
    public var bytes: Bytes
    /// The bar's length from 0 to 1, against the largest row, which is the first unless macOS or the rest outweigh it.
    public var fraction: Double

    public var id: Item { item }

    public init(item: Item, bytes: Bytes, fraction: Double) {
        self.item = item
        self.bytes = bytes
        self.fraction = fraction
    }

    /// The app's name, "macOS", or "12 more apps".
    public func title(name: (AppKey) -> String) -> String {
        switch item {
        case .app(let app): name(app)
        case .macOS: "macOS"
        case .more(let count): count == 1 ? "1 more app" : "\(count) more apps"
        }
    }

    /// The apps with the most bytes, then macOS, then the rest in one row. Rows with no bytes are left out.
    static func ranking(_ apps: [(AppKey, Bytes)]) -> [RankLine] {
        let perApp = Dictionary(apps.map { ($0, max(0, $1)) }, uniquingKeysWith: { $0.saturatingAdd($1) })
        let system = AppleBasics.essentials.union([.other])
        let named = perApp.filter { !system.contains($0.key) && $0.value > 0 }.sorted {
            $0.value != $1.value ? $0.value > $1.value : String(describing: $0.key) < String(describing: $1.key)
        }
        let macOS = perApp.filter { system.contains($0.key) }.values.reduce(Bytes(0)) { $0.saturatingAdd($1) }
        let rest = named.dropFirst(shownApps)
        var rows = named.prefix(shownApps).map { (Item.app($0.key), $0.value) }
        if macOS > 0 { rows.append((.macOS, macOS)) }
        if !rest.isEmpty { rows.append((.more(rest.count), rest.reduce(Bytes(0)) { $0.saturatingAdd($1.value) })) }
        let largest = rows.map(\.1).max() ?? 0
        return rows.map { RankLine(item: $0, bytes: $1, fraction: largest > 0 ? Double($1) / Double(largest) : 0) }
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
    /// The plan's size spread evenly over its days.
    public let evenPace: Bytes
    /// What the total line shows. It can differ from the bars, since a correction has no day.
    public let used: Bytes
    public let isCurrent: Bool
    /// An earlier period exists and something was saved before this one.
    public let canGoBack: Bool
    /// No saved hours, live usage or carrier figure to show.
    public let isEmpty: Bool
    public let ranking: [RankLine]
    /// The plan's correction when the total includes it.
    private let correction: Bytes?
    private let daysLeft: Int
    /// A past period outside this year names its years, so two periods never read the same.
    private let showsYear: Bool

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
        for hour in history.hours where hour.start >= from && hour.start < period.end {
            let day = CalendarDay(hour.start, calendar: calendar)
            perDay[day] = (perDay[day] ?? 0).saturatingAdd(max(0, hour.totals.total))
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
        ranking = RankLine.ranking(history.apps.map { ($0.app, $0.totals.total) })
        daysLeft = plan.daysLeft(on: now, calendar: calendar)
        showsYear = !isCurrent && (firstDay.year != today.year || lastDay.year != today.year)
    }

    /// "14 Nov to 13 Dec", the period's first and last day.
    public func title(_ wording: Wording) -> String {
        wording.range(from: firstDay, through: lastDay, withYear: showsYear)
    }

    /// "17.6 GB"
    public func totalFigure(_ wording: Wording) -> String {
        wording.usedFigure(used, of: plan.size)
    }

    /// "of 30 GB used · 12.4 GB left · 13 days left", or "of 30 GB used" once the period is over.
    public func totalCaption(_ wording: Wording) -> String {
        let head = "of \(wording.bytes(plan.size)) used"
        guard isCurrent else { return head }
        let left = max(0, plan.size.saturatingAdd(-used))
        return "\(head) · \(wording.bytes(left, rounding: .down)) left · \(wording.dayCount(daysLeft)) left"
    }

    public func totalLine(_ wording: Wording) -> String {
        "\(totalFigure(wording)) \(totalCaption(wording))"
    }

    public var rankingTitle: String { "Top apps this period" }

    /// What the dashed line and the dark bar mean.
    public func paceLine(_ wording: Wording) -> String {
        let pace = "Dashed line: an even pace of \(wording.bytes(evenPace)) a day"
        guard let today = days.last, today.isToday else { return pace }
        return pace + " · dark bar: today, \(wording.bytes(today.bytes)) so far"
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
    /// Every hour of the day in order, zero-filled: 23 or 25 on a clock change.
    public let hours: [HourUsage]
    public let ranking: [RankLine]

    /// Today's ranking comes from `snapshot` while the Mac is on this plan, else from the saved apps.
    public init(
        day: CalendarDay, plan: Plan, history: UsageHistory, snapshot: FilterSnapshot?, now: Date, calendar: Calendar
    ) {
        let start = day.start(in: calendar)
        let end = day.adding(1).start(in: calendar)
        var perHour: [Date: UsageTotals] = [:]
        for hour in history.hours where hour.start >= start && hour.start < end {
            let slot = calendar.dateInterval(of: .hour, for: hour.start)?.start ?? hour.start
            let current = perHour[slot] ?? .zero
            perHour[slot] = UsageTotals(
                bytesIn: current.bytesIn.saturatingAdd(max(0, hour.totals.bytesIn)),
                bytesOut: current.bytesOut.saturatingAdd(max(0, hour.totals.bytesOut)))
        }
        var hours: [HourUsage] = []
        // A day has at most 25 hours.
        for offset in 0..<25 {
            guard let slot = calendar.date(byAdding: .hour, value: offset, to: start), slot < end else { break }
            hours.append(HourUsage(start: slot, totals: perHour[slot] ?? .zero))
        }

        self.day = day
        isToday = day == CalendarDay(now, calendar: calendar)
        self.hours = hours
        if isToday, let snapshot, snapshot.planID == plan.id {
            ranking = RankLine.ranking(snapshot.apps.map { ($0.app, $0.today.total) })
        } else {
            ranking = RankLine.ranking(history.apps.map { ($0.app, $0.totals.total) })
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
