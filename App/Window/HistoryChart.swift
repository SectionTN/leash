import Charts
import LeashCore
import SwiftUI

struct HistoryChart: View {
    let history: PlanHistory
    @Binding var position: HistoryPosition
    @Environment(\.colorSchemeContrast) private var contrast
    private let wording = Wording.current

    private var selected: DayUsage? {
        history.days.first { $0.day == position.highlighted }
    }

    var body: some View {
        VStack(spacing: 8) {
            Chart {
                ForEach(history.days) { usage in
                    BarMark(
                        x: .value("Day", usage.day.start(in: .leash), unit: .day, calendar: .leash),
                        y: .value("Data", Double(usage.bytes))
                    )
                    .foregroundStyle(Color.accentColor.opacity(usage.isToday ? 1 : contrast == .increased ? 0.35 : 0.5))
                    .accessibilityLabel(wording.dayInFull(usage.day))
                    .accessibilityValue(wording.spoken(usage.bytes))
                }
                RuleMark(y: .value("Even pace", Double(history.evenPace)))
                    .foregroundStyle(.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [5, 4]))
                    .accessibilityHidden(true)
                if let selected {
                    RuleMark(x: .value("Selected day", selected.day.start(in: .leash), unit: .day, calendar: .leash))
                        .foregroundStyle(.primary)
                        .accessibilityHidden(true)
                }
            }
            .chartXScale(
                domain: (history.days.first?.day.start(in: .leash) ?? history.period.start)...history.period.end
            )
            .chartXAxis(.hidden)
            .chartYAxis { HistoryChart.dataAxis }
            .chartOverlay { proxy in
                GeometryReader { geometry in
                    Rectangle().fill(.clear).contentShape(Rectangle())
                        .onTapGesture { location in
                            guard let frame = proxy.plotFrame.map({ geometry[$0] }), frame.contains(location),
                                let date = proxy.value(atX: location.x - frame.minX, as: Date.self)
                            else { return }
                            position.open(CalendarDay(date, calendar: .leash), in: history.days)
                        }
                        .accessibilityHidden(true)
                }
            }
            .frame(height: 180)
            .focusable()
            .onKeyPress(.leftArrow) { move(.earlier) }
            .onKeyPress(.rightArrow) { move(.later) }
            .onKeyPress(keys: [.return, .space], phases: .down) { _ in
                openSelection()
                return .handled
            }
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

            HStack(alignment: .firstTextBaseline) {
                Text(wording.day(history.days.first?.day ?? history.firstDay)).fixedSize()
                Spacer(minLength: 10)
                Text(history.paceLine(wording))
                    .multilineTextAlignment(.center)
                    .accessibilityLabel(history.paceLine(wording.forVoiceOver))
                Spacer(minLength: 10)
                Text(wording.day(history.lastDay)).fixedSize()
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            if selected != nil { Text(selectionText(wording)).font(.headline).accessibilityHidden(true) }
        }
        .monospacedDigit()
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

    struct Hours: View {
        let history: DayHistory

        var body: some View {
            let wording = Wording.current
            let calendar = Calendar.leash
            let labels = [0, 6, 12, 18].compactMap { hour in
                history.hours.first { calendar.component(.hour, from: $0.start) == hour }?.start
            }
            Chart(history.hours, id: \.start) { hour in
                if let interval = calendar.usageHour(containing: hour.start) {
                    BarMark(
                        x: .value("Hour", interval.start..<interval.end),
                        y: .value("Data", Double(hour.totals.total))
                    )
                    .accessibilityLabel(wording.timeWithOffset(hour.start))
                    .accessibilityValue(wording.spoken(hour.totals.total))
                }
            }
            .chartXAxis {
                AxisMarks(values: labels) { value in
                    if let date = value.as(Date.self) {
                        AxisValueLabel { Text(wording.time(date)) }
                    }
                }
            }
            .chartYAxis { HistoryChart.dataAxis }
            .frame(height: 200)
            .accessibilityLabel(history.accessibilitySummary(wording))
        }
    }

    static var dataAxis: some AxisContent {
        AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { tick in
            AxisGridLine()
            if let amount = tick.as(Double.self), amount >= 0, amount < Double(Bytes.max) {
                AxisValueLabel { Text(Wording.current.bytes(Bytes(amount))) }
            }
        }
    }
}
