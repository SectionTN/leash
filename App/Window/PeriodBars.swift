import LeashCore
import SwiftUI

/// Reads the days of a plan's current period. Nil until they are known.
struct PeriodDays<Content: View>: View {
    let control: FilterControl
    let plan: Plan
    @ViewBuilder let content: (PlanHistory?) -> Content
    @State private var loader = HistoryLoader()

    var body: some View {
        let now = control.now
        let current = HistoryPosition()
        let request = current.request(plan: plan, now: now, calendar: .leash)
        let query = loader.query(
            request, reachable: control.reachable, snapshot: control.snapshot, now: now, retry: 0)
        content(history(loader.state(for: request), of: current.period(plan: plan, now: now, calendar: .leash)))
            .task(id: query) { await loader.follow(query, control: control) }
    }

    private func history(_ state: HistoryLoader.State, of period: PlanPeriod) -> PlanHistory? {
        guard case .loaded(let hours) = state else { return nil }
        return PlanHistory(
            plan: plan, period: period, history: hours, snapshot: control.snapshot, now: control.now,
            calendar: .leash)
    }
}

/// One small bar for each day of the period: the days so far, today, and an even share for each day to come.
struct PeriodBars: View {
    static let width: CGFloat = 214
    static let height: CGFloat = 40

    let history: PlanHistory?

    var body: some View {
        // The room stays while the days are read, so nothing moves when they arrive.
        Color.clear
            .frame(minWidth: 0, idealWidth: Self.width, maxWidth: .infinity)
            .frame(height: Self.height)
            .overlay {
                if let history {
                    Bars(days: history.days, toCome: history.daysToCome, evenPace: history.evenPace).equatable()
                        .accessibilityElement()
                        .accessibilityLabel(history.accessibilitySummary(.current))
                }
            }
    }
}

/// Compared by value, so the figures of every second don't draw the same bars again.
private struct Bars: View, Equatable {
    let days: [DayUsage]
    let toCome: Int
    let evenPace: Bytes

    var body: some View {
        Canvas { context, size in
            let tallest = Double(max(evenPace, days.map(\.bytes).max() ?? 0, 1))
            let step = size.width / Double(max(1, days.count + toCome))
            let gap = min(2, step * 0.3)
            func draw(_ index: Int, _ bytes: Bytes, _ colour: Color) {
                // A day without data still shows its place.
                let height = max(1.5, size.height * Double(bytes) / tallest)
                let bar = CGRect(
                    x: Double(index) * step, y: size.height - height, width: step - gap, height: height)
                let radius = min(1.5, bar.width / 2)
                context.fill(
                    Path(roundedRect: bar, cornerRadii: .init(topLeading: radius, topTrailing: radius)),
                    with: .color(colour))
            }
            for (index, day) in days.enumerated() {
                draw(index, day.bytes, day.isToday ? DayColour.ink : DayColour.ink.opacity(0.56))
            }
            for index in 0..<toCome { draw(days.count + index, evenPace, .white.opacity(0.36)) }
        }
    }
}
