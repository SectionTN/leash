import LeashCore
import SwiftUI

/// The days of a period as bars, with the dog on the one you point at.
struct HistoryChart: View {
    let history: PlanHistory
    let measures: WindowMeasures
    let mood: DayMood
    let playing: Bool
    /// Whether the bars rise when the chart opens.
    let rises: Bool
    @Binding var position: HistoryPosition
    /// Where on the screen the pointer was last.
    @Binding var pointer: CGPoint?
    private let wording = Wording.current

    private var selected: DayUsage? {
        history.days.first { $0.day == position.highlighted }
    }

    var body: some View {
        GeometryReader { scene in
            let stage = ChartStage(width: scene.size.width, measures: measures)
            let row = stage.row(of: history.days.count + history.daysToCome)
            let perByte = stage.tallest / Double(max(history.evenPace, history.days.map(\.bytes).max() ?? 0, 1))
            let heights = history.days.map { Double($0.bytes) * perByte }
            let pace = Double(history.evenPace) * perByte
            let marked = history.days.firstIndex { $0.day == position.highlighted } ?? history.restingDay
            ZStack(alignment: .topLeading) {
                ChartBars(row: row, bars: bars(heights, pace: pace, marked: marked), ground: stage.ground, rises: rises)
                    .equatable()
                EvenPace(
                    label: history.paceLabel(wording), spoken: history.paceLine(wording.forVoiceOver), mood: mood,
                    y: stage.ground - pace,
                    // The label keeps away from the end where the dog rests.
                    isLeading: row.middle(of: history.restingDay) > stage.width * 0.8,
                    row: row, heights: heights, pace: pace)
                ChartDates(
                    row: row, labels: history.labels(slot: row.slot, wording: wording), ground: stage.ground, mood: mood
                )
                .equatable()
                BarWalker(
                    index: marked, roofs: .bars(row, heights: heights), ground: stage.ground, scale: stage.dog,
                    playing: playing
                )
                .equatable()
                // An empty period has nothing to point at or to read.
                if !history.isEmpty { input(row, stage) }
            }
        }
    }

    private func bars(_ heights: [Double], pace: Double, marked: Int) -> [ChartBars.Bar] {
        zip(history.days, heights).enumerated().map { index, day in
            ChartBars.Bar(height: day.1, kind: day.0.isToday || index == marked ? .marked : .past)
        } + Array(repeating: ChartBars.Bar(height: pace, kind: .toCome), count: history.daysToCome)
    }

    /// The part of the scene that takes the pointer and the keys, and that VoiceOver reads.
    private func input(_ row: BarRow, _ stage: ChartStage) -> some View {
        /// A day to come has no data, so today stands for it.
        func day(at x: Double) -> CalendarDay? {
            history.days.isEmpty ? nil : history.days[min(history.days.count - 1, row.index(at: x))].day
        }
        return Color.clear
            .contentShape(.rect)
            .onContinuousHover { phase in
                // A chart that comes or goes under a resting pointer leaves the day of the keyboard alone.
                guard NSEvent.mouseLocation != pointer else { return }
                pointer = NSEvent.mouseLocation
                switch phase {
                case .active(let point): position.point(at: day(at: point.x), in: history.days)
                case .ended: position.point(at: nil, in: history.days)
                }
            }
            .onTapGesture { point in
                if let day = day(at: point.x) { position.open(day, in: history.days) }
            }
            .focusable()
            .onKeyPress(.leftArrow) { move(.earlier) }
            .onKeyPress(.rightArrow) { move(.later) }
            .onKeyPress(keys: [.return, .space], phases: .down) { _ in
                openSelection()
                return .handled
            }
            .accessibilityElement()
            .accessibilityLabel(history.accessibilitySummary(wording))
            .accessibilityValue(selectionText(wording.forVoiceOver))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: _ = move(.later)
                case .decrement: _ = move(.earlier)
                @unknown default: break
                }
            }
            .accessibilityAction(named: "Show This Day's Apps") { openSelection() }
            .accessibilityChartDescriptor(
                ChartDescriptor(
                    title: "Data used per day", summary: history.accessibilitySummary(wording),
                    bars: history.days.map { (wording.dayInFull($0.day), $0.bytes) })
            )
            .padding(.top, stage.ground - stage.reach)
    }

    private func move(_ direction: HistoryPosition.Direction) -> KeyPress.Result {
        position.move(direction, in: history.days)
        return .handled
    }

    private func openSelection() {
        if let day = selected ?? history.days.last { position.open(day.day, in: history.days) }
    }

    private func selectionText(_ wording: Wording) -> String {
        guard let selected else { return "" }
        return "\(wording.dayInFull(selected.day)), \(wording.bytes(selected.bytes))"
    }

    /// The dashed line an even use of the plan would follow, with the data it stands for.
    private struct EvenPace: View {
        let label: String
        let spoken: String
        let mood: DayMood
        let y: Double
        let isLeading: Bool
        let row: BarRow
        let heights: [Double]
        let pace: Double

        /// Bars that stand taller than the line pass behind its label.
        private var isCovered: Bool {
            let room = 96.0
            let ends = isLeading ? (0, room) : (row.width - room, row.width)
            return heights.enumerated().contains { index, height in
                height > pace + 2 && row.span(of: index).overlaps(ends.0...ends.1)
            }
        }

        var body: some View {
            Path { $0.addLines([CGPoint(x: 0, y: y), CGPoint(x: row.width, y: y)]) }
                .stroke(DayColour.ink.opacity(0.55), style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                .accessibilityHidden(true)
            Text(label)
                .font(.system(size: 12, weight: .bold)).monospacedDigit()
                .foregroundStyle(DayColour.ink)
                .padding(.horizontal, 6)
                .padding(.vertical, 1)
                .background { if isCovered { Capsule().fill(DayColour.field(mood)) } }
                .accessibilityLabel(spoken)
                .accessibilitySortPriority(-1)
                .frame(maxWidth: .infinity, alignment: isLeading ? .leading : .trailing)
                .padding(.leading, 10)
                .padding(.trailing, 6)
                .alignmentGuide(.top) { $0[.bottom] - y + 5 }
        }
    }
}

/// The hours of one day as bars, with the dog on the busiest one.
struct DayChart: View {
    let history: DayHistory
    let measures: WindowMeasures
    let mood: DayMood
    let playing: Bool
    let rises: Bool
    private let wording = Wording.current

    var body: some View {
        GeometryReader { scene in
            let stage = ChartStage(width: scene.size.width, measures: measures)
            let row = stage.row(of: history.hours.count)
            let perByte = stage.tallest / Double(max(1, history.hours.map(\.totals.total).max() ?? 1))
            let heights = history.hours.map { Double($0.totals.total) * perByte }
            ZStack(alignment: .topLeading) {
                ChartBars(
                    row: row,
                    bars: heights.enumerated().map {
                        .init(height: $1, kind: $0 == history.busiest ? .marked : .past)
                    }, ground: stage.ground, rises: rises
                )
                .equatable()
                ChartDates(
                    row: row, labels: history.labels(calendar: .leash, wording: wording), ground: stage.ground,
                    mood: mood
                )
                .equatable()
                // A day without data keeps the dog in the middle, on the ground.
                BarWalker(
                    index: history.busiest ?? history.hours.count / 2, roofs: .bars(row, heights: heights),
                    ground: stage.ground, scale: stage.dog, playing: playing
                )
                .equatable()
                Color.clear
                    .padding(.top, stage.ground - stage.reach)
                    .accessibilityElement()
                    .accessibilityLabel(history.accessibilitySummary(wording))
                    .accessibilityChartDescriptor(
                        ChartDescriptor(
                            title: "Data used per hour", summary: history.accessibilitySummary(wording),
                            bars: history.hours.map { (wording.timeWithOffset($0.start), $0.totals.total) })
                    )
                    .accessibilityChildren {
                        HStack(spacing: 0) {
                            ForEach(history.hours, id: \.start) { hour in
                                Rectangle()
                                    .accessibilityLabel(wording.timeWithOffset(hour.start))
                                    .accessibilityValue(wording.spoken(hour.totals.total))
                            }
                        }
                    }
            }
        }
    }
}
