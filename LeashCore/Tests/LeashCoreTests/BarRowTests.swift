import Testing

@testable import LeashCore

struct BarRowTests {
    func isClose(_ first: Double, _ second: Double) -> Bool { abs(first - second) < 0.000_001 }

    @Test func aMonthHasAGapBetweenItsBars() {
        let row = BarRow(count: 30, width: 738, gap: 3, widest: 96)
        #expect(isClose(row.slot, 24.6))
        #expect(isClose(row.bar, 21.6))
        #expect(isClose(row.middle(of: 0), 12.3))
        let last = row.span(of: 29)
        #expect(isClose(last.lowerBound, 714.9) && isClose(last.upperBound, 736.5))
    }

    @Test func aYearShrinksItsGapsInsteadOfItsBars() {
        let row = BarRow(count: 365, width: 738, gap: 3, widest: 96)
        #expect(isClose(row.bar, row.slot * 0.7))
        #expect(row.bar > 1.4)
    }

    @Test func aSingleDayStandsInTheMiddleAndNeverFillsTheChart() {
        let row = BarRow(count: 1, width: 738, gap: 3, widest: 96)
        #expect(row.span(of: 0) == 321...417)
    }

    @Test(arguments: [0, 200, 364])
    func aMarkedBarStaysWideEnoughToSeeAndInsideTheChart(index: Int) {
        let row = BarRow(count: 365, width: 214, gap: 2, widest: 28)
        let span = row.span(of: index, atLeast: 3)
        #expect(isClose(span.upperBound - span.lowerBound, 3))
        #expect(span.lowerBound >= 0 && span.upperBound <= 214)
        #expect(span.contains(row.middle(of: index)))
        let wide = BarRow(count: 30, width: 738, gap: 3, widest: 96)
        #expect(wide.span(of: 4, atLeast: 3) == wide.span(of: 4))
    }

    @Test func aPointInAGapOrPastAnEndBelongsToTheNearestBar() {
        let row = BarRow(count: 30, width: 600, gap: 3, widest: 96)
        #expect(row.index(at: 0) == 0)
        #expect(row.index(at: 19.9) == 0)
        #expect(row.index(at: 20) == 1)
        #expect(row.index(at: -8) == 0)
        #expect(row.index(at: 640) == 29)
    }
}
