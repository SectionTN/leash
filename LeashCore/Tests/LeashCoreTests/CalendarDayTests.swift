import Foundation
import Testing

@testable import LeashCore

struct CalendarDayTests {
    let utc = TimeZone(identifier: "UTC")!
    /// 2 Dec 2026, 12:00 UTC.
    let noon = Date(timeIntervalSince1970: 1_796_212_800)

    func calendar(_ identifier: Calendar.Identifier) -> Calendar {
        var calendar = Calendar(identifier: identifier)
        calendar.timeZone = utc
        return calendar
    }

    @Test func dayIsGregorianWhateverCalendarRecordsIt() {
        let gregorian = CalendarDay(year: 2026, month: 12, day: 2)
        #expect(CalendarDay(noon, calendar: calendar(.gregorian)) == gregorian)
        #expect(CalendarDay(noon, calendar: calendar(.buddhist)) == gregorian)
        #expect(CalendarDay(noon, calendar: calendar(.japanese)) == gregorian)
        #expect(CalendarDay(noon, calendar: calendar(.islamicUmmAlQura)) == gregorian)
    }

    @Test func dayStartsAtTheSameMomentWhateverCalendarReadsIt() {
        let day = CalendarDay(year: 2026, month: 12, day: 2)
        let midnight = Date(timeIntervalSince1970: 1_796_169_600)
        #expect(day.start(in: calendar(.gregorian)) == midnight)
        #expect(day.start(in: calendar(.buddhist)) == midnight)
        #expect(day.start(in: calendar(.islamicUmmAlQura)) == midnight)
    }

    @Test func leashCalendarIsGregorianInTheMacTimeZone() {
        #expect(Calendar.leash.identifier == .gregorian)
        #expect(Calendar.leash.timeZone.identifier == TimeZone.current.identifier)
    }
}
