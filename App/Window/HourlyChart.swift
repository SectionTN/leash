import Charts
import LeashCore
import SwiftUI

/// Keep the dense series across live updates to the rest of the window.
struct HourlyChart: View {
    let request: HistoryRequest
    let history: UsageHistory
    let now: Date
    @Binding var position: HistoryPosition
    let days: [DayUsage]
    @State private var series: HourlyHistory?
    @State private var selection: Date?
    private let wording = Wording.current

    private struct Input: Equatable {
        let hours: [HourUsage]
        let currentHour: Date?
    }

    var body: some View {
        Group {
            if let series, let last = series.hours.last {
                let selected = selection.flatMap { series.nearest(to: $0) } ?? last
                VStack(alignment: .leading, spacing: 10) {
                    plot(series, selected: selected)
                    HStack {
                        Text(summary(selected, wording)).monospacedDigit()
                            .accessibilityLabel(summary(selected, wording.forVoiceOver))
                        Spacer()
                        Button("Show Day") { open(selected) }
                    }
                    Text("Saved hourly traffic excludes carrier corrections.")
                        .font(.callout).foregroundStyle(.secondary)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, minHeight: 180)
            }
        }
        .task(id: Input(hours: history.hours, currentHour: Calendar.leash.dateInterval(of: .hour, for: now)?.start)) {
            let (request, history, now) = (request, history, now)
            let result = await Task.detached(priority: .userInitiated) {
                HourlyHistory(request: request, history: history, now: now, calendar: .leash)
            }.value
            if !Task.isCancelled { series = result }
        }
    }

    private func plot(_ series: HourlyHistory, selected: HourUsage) -> some View {
        Chart {
            LinePlot(series.hours, x: .value("Hour", \.start), y: .value("Data", \.plottedBytes))
                .foregroundStyle(Color.accentColor)
            RuleMark(x: .value("Selected hour", selected.start)).foregroundStyle(.secondary)
            PointMark(x: .value("Hour", selected.start), y: .value("Data", selected.plottedBytes))
                .foregroundStyle(Color.accentColor)
        }
        .chartYAxis { HistoryChart.dataAxis }
        .chartXSelection(value: Binding(get: { selection }, set: { if let date = $0 { selection = date } }))
        .frame(height: 180)
        .focusable()
        .onKeyPress(.leftArrow) { move(-1, from: selected, in: series) }
        .onKeyPress(.rightArrow) { move(1, from: selected, in: series) }
        .onKeyPress(.return) {
            open(selected)
            return .handled
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Data used each hour")
        .accessibilityValue(summary(selected, wording.forVoiceOver))
        .accessibilityAdjustableAction { direction in
            _ = move(direction == .increment ? 1 : -1, from: selected, in: series)
        }
        .accessibilityAction { open(selected) }
    }

    private func move(_ step: Int, from hour: HourUsage, in series: HourlyHistory) -> KeyPress.Result {
        selection = series.nearest(to: hour.start.addingTimeInterval(Double(step) * 3600))?.start
        return .handled
    }

    private func open(_ hour: HourUsage) {
        position.open(CalendarDay(hour.start, calendar: .leash), in: days)
    }

    private func summary(_ hour: HourUsage, _ wording: Wording) -> String {
        let date = wording.dayInFull(CalendarDay(hour.start, calendar: .leash))
        return "\(date), \(wording.timeWithOffset(hour.start)) · \(wording.bytes(hour.totals.total))"
    }
}

extension HourUsage {
    fileprivate var plottedBytes: Double { Double(totals.total) }
}
