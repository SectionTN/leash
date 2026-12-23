import LeashCore
import SwiftUI

/// The hours of a period as one line filled to the ground, with the dog on the hour you point at.
struct HourlyChart: View {
    let line: HourLine
    /// The days of the period, which share their places and their dates with the chart of the days.
    let history: PlanHistory
    let measures: WindowMeasures
    let mood: DayMood
    let playing: Bool
    let rises: Bool
    @Binding var position: HistoryPosition
    /// The hour chosen, which stays when the pointer leaves, so it can be opened with the button beside the figure.
    @Binding var hour: Int?
    /// Where the pointer was in the chart, so one that rests over a new chart chooses no hour.
    @Binding var pointer: CGPoint?
    private let wording = Wording.current

    var body: some View {
        GeometryReader { scene in
            let stage = ChartStage(width: scene.size.width, measures: measures)
            let row = stage.row(of: history.days.count + history.daysToCome)
            let perByte = stage.tallest / Double(max(1, line.most))
            ZStack(alignment: .topLeading) {
                HourShape(line: line, slot: row.slot, perByte: perByte, ground: stage.ground, rises: rises).equatable()
                dates(row, stage).equatable()
                if let last = line.points.indices.last {
                    let index = min(hour ?? last, last)
                    let point = line.points[index]
                    mark(at: point.place * row.slot, height: Double(point.hour.totals.total) * perByte, on: stage)
                    BarWalker(
                        index: index, roofs: .line(line, days: row, height: perByte), ground: stage.ground,
                        scale: stage.dog, playing: playing
                    )
                    .equatable()
                    input(at: index, row, stage)
                }
            }
        }
    }

    /// The days of the period, or the times of its only day.
    private func dates(_ row: BarRow, _ stage: ChartStage) -> ChartDates {
        let times = history.times(calendar: .leash, wording: wording)
        return ChartDates(
            row: times.map { stage.row(of: $0.hours) } ?? row,
            labels: times?.labels ?? history.labels(slot: row.slot, wording: wording), ground: stage.ground, mood: mood)
    }

    /// A post from the ground to the top of an hour, for the dog to sit on.
    private func mark(at x: Double, height: Double, on stage: ChartStage) -> some View {
        // The top never sinks into the dates, even at an hour without data.
        let height = max(8, height)
        return ZStack(alignment: .top) {
            Rectangle().frame(width: 2, height: height)
            Circle().frame(width: 8, height: 8)
        }
        .foregroundStyle(.white)
        .frame(width: 8)
        .offset(x: x - 4, y: stage.ground - height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func input(at index: Int, _ row: BarRow, _ stage: ChartStage) -> some View {
        Color.clear
            .contentShape(.rect)
            .onContinuousHover { phase in
                guard case .active(let point) = phase, point != pointer else { return }
                pointer = point
                hour = line.nearest(to: point.x / row.slot)
            }
            .onTapGesture { point in
                if let index = line.nearest(to: point.x / row.slot) { open(index, byPointer: true) }
            }
            .focusable()
            .onKeyPress(.leftArrow) { move(to: index - 1) }
            .onKeyPress(.rightArrow) { move(to: index + 1) }
            .onKeyPress(keys: [.return, .space], phases: .down) { _ in
                open(index, byPointer: false)
                return .handled
            }
            .accessibilityElement()
            .accessibilityLabel("Data used each hour")
            .accessibilityValue(summary(of: index))
            .accessibilityAdjustableAction { direction in
                _ = move(to: direction == .increment ? index + 1 : index - 1)
            }
            .accessibilityAction { open(index, byPointer: false) }
            .padding(.top, stage.ground - stage.reach)
    }

    private func move(to index: Int) -> KeyPress.Result {
        hour = min(line.points.count - 1, max(0, index))
        return .handled
    }

    private func open(_ index: Int, byPointer: Bool) {
        let day = CalendarDay(line.points[index].hour.start, calendar: .leash)
        position.open(day, in: history.days, byPointer: byPointer)
    }

    private func summary(of index: Int) -> String {
        let hour = line.points[index].hour
        let date = wording.dayInFull(CalendarDay(hour.start, calendar: .leash))
        return "\(date), \(wording.timeWithOffset(hour.start)) · \(wording.spoken(hour.totals.total))"
    }
}

/// The line of the hours, today darker than the days before it.
private struct HourShape: View, Equatable {
    let line: HourLine
    let slot: Double
    let perByte: Double
    let ground: Double
    let rises: Bool

    var body: some View {
        RisingCanvas(count: 1, rises: rises) { context, share in
            let today = line.today ?? line.points.count
            context.fill(path(0..<today, share(0)), with: .color(DayColour.ink.opacity(0.56)))
            // Today starts from the last hour before it, so the line has no gap.
            context.fill(path(max(0, today - 1)..<line.points.count, share(0)), with: .color(DayColour.ink))
        }
    }

    private func path(_ hours: Range<Int>, _ share: Double) -> Path {
        guard hours.count > 1 else { return Path() }
        let points = line.points[hours]
        return Path { path in
            path.move(to: CGPoint(x: points[hours.lowerBound].place * slot, y: ground))
            for point in points {
                let height = Double(point.hour.totals.total) * perByte * share
                path.addLine(to: CGPoint(x: point.place * slot, y: ground - height))
            }
            path.addLine(to: CGPoint(x: points[hours.upperBound - 1].place * slot, y: ground))
            path.closeSubpath()
        }
    }
}
