import Foundation

/// The large figure of History with the words beside it: a period, the day pointed at, an open day or an hour.
public struct HistoryHeadline: Equatable, Sendable {
    /// What the figure counts.
    public let bytes: Bytes
    public let figure: String
    /// What stands beside the figure, a row each.
    public let lines: [String]
    /// The whole headline as VoiceOver reads it, with units and days in full.
    public let spoken: String

    /// A day outside the period reads as the period.
    public init(history: PlanHistory, pointed: CalendarDay?, wording: Wording) {
        let voice = wording.forVoiceOver
        if let day = history.days.first(where: { $0.day == pointed }) {
            func line(_ wording: Wording) -> String {
                day.isToday ? "used today" : "used on \(wording.weekday(day.day, withYear: history.showsYear))"
            }
            self.init(
                bytes: day.bytes, figure: wording.bytes(day.bytes), lines: [line(wording)],
                spoken: "\(voice.bytes(day.bytes)) \(line(voice)).")
            return
        }
        let size = history.plan.size
        // A period that is over has no days left, so its dates say which one it is.
        func second(_ wording: Wording) -> String {
            guard history.isCurrent else { return history.title(wording) }
            let left = max(0, size.saturatingAdd(-history.used))
            return "\(wording.bytes(left, rounding: .down)) left for \(wording.dayCount(history.daysLeft))"
        }
        self.init(
            bytes: history.used, figure: wording.usedFigure(history.used, of: size),
            lines: ["of \(wording.bytes(size)) used", second(wording)],
            spoken: "\(voice.usedFigure(history.used, of: size)) of \(voice.bytes(size)) used. \(second(voice)).")
    }

    public init(day: DayHistory, wording: Wording) {
        self.init(
            day.used, lines: day.isToday ? ["used today"] : ["used on", wording.dayInFull(day.day)], wording: wording)
    }

    public init(hour: HourUsage, wording: Wording) {
        let date = wording.dayInFull(CalendarDay(hour.start, calendar: wording.calendar))
        self.init(hour.totals.total, lines: ["on \(date)", "at \(wording.hour(hour.start))"], wording: wording)
    }

    /// Lines that VoiceOver reads as they are written.
    private init(_ bytes: Bytes, lines: [String], wording: Wording) {
        self.init(
            bytes: bytes, figure: wording.bytes(bytes), lines: lines,
            spoken: "\(wording.forVoiceOver.bytes(bytes)) \(lines.joined(separator: " ")).")
    }

    private init(bytes: Bytes, figure: String, lines: [String], spoken: String) {
        self.bytes = bytes
        self.figure = figure
        self.lines = lines
        self.spoken = spoken
    }
}

extension Wording {
    /// "Thu 3 Dec", or "Thursday 3 December" for VoiceOver.
    func weekday(_ day: CalendarDay, withYear: Bool) -> String {
        var shown = locale.calendar
        shown.timeZone = timeZone
        var style = Date.FormatStyle(locale: locale, calendar: shown, timeZone: timeZone)
            .weekday(unitsInFull ? .wide : .abbreviated).day().month(unitsInFull ? .wide : .abbreviated)
        if withYear { style = style.year() }
        return day.start(in: calendar).formatted(style)
    }

    /// "14:00", with its offset near a clock change, where the same time can come twice.
    func hour(_ start: Date) -> String {
        let near = TimeInterval(2 * 3600)
        guard let change = timeZone.nextDaylightSavingTimeTransition(after: start - near), change < start + near else {
            return time(start)
        }
        return timeWithOffset(start)
    }
}
