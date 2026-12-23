import LeashCore
import SwiftUI

/// What is known of the days of a plan's current period.
enum PeriodDays: Equatable {
    case reading
    case unavailable
    case known(PlanHistory)
}

/// Reads the days of a plan's current period.
struct PeriodDaysReader<Content: View>: View {
    let control: FilterControl
    let plan: Plan
    @ViewBuilder let content: (PeriodDays) -> Content
    @State private var loader = HistoryLoader()
    @State private var cache = PlanHistoryCache()
    @Environment(\.controlActiveState) private var activity

    var body: some View {
        let now = control.now
        let current = HistoryPosition()
        let request = current.request(plan: plan, now: now, calendar: .leash)
        let query = loader.query(
            request, reachable: control.reachable, snapshot: control.snapshot, now: now, retry: 0)
        let reading = HistoryReading(query: query, inFront: activity != .inactive)
        content(days(loader.state(for: request), of: current.period(plan: plan, now: now, calendar: .leash)))
            .task(id: reading) { await loader.follow(query, control: control, inFront: reading.inFront) }
    }

    private func days(_ state: HistoryLoader.State, of period: PlanPeriod) -> PeriodDays {
        switch state {
        case .loading: .reading
        case .failed: .unavailable
        case .loaded(let hours):
            .known(
                cache.history(
                    plan: plan, period: period, hours: hours, snapshot: control.snapshot, now: control.now,
                    calendar: .leash))
        }
    }
}

/// One small bar for each day of the period: the days so far, today, and an even share for each day to come.
struct PeriodBars: View {
    let days: PeriodDays
    /// A narrow window gives the bars the width of the figure over them.
    let isNarrow: Bool

    var body: some View {
        if days != .unavailable {
            // The room stays while the days are read, so nothing moves when they arrive.
            Color.clear
                .frame(minWidth: 0, idealWidth: isNarrow ? 0 : 214, maxWidth: .infinity)
                .frame(height: isNarrow ? 32 : 40)
                .overlay {
                    if case .known(let history) = days {
                        Bars(days: history.days, toCome: history.daysToCome, evenPace: history.evenPace).equatable()
                            .accessibilityElement()
                            .accessibilityLabel(history.accessibilitySummary(.current))
                    }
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
            let row = BarRow(count: days.count + toCome, width: size.width, gap: 2, widest: 28)
            func draw(_ index: Int, _ bytes: Bytes, _ colour: Color, atLeast width: Double = 0) {
                // A day without data still shows its place.
                let height = max(1.5, size.height * Double(bytes) / tallest)
                let span = row.span(of: index, atLeast: width)
                let bar = CGRect(
                    x: span.lowerBound, y: size.height - height, width: span.upperBound - span.lowerBound,
                    height: height)
                let radius = min(1.5, bar.width / 2)
                context.fill(
                    Path(roundedRect: bar, cornerRadii: .init(topLeading: radius, topTrailing: radius)),
                    with: .color(colour))
            }
            for index in 0..<toCome { draw(days.count + index, evenPace, .white.opacity(0.36)) }
            for (index, day) in days.enumerated() where !day.isToday {
                draw(index, day.bytes, DayColour.ink.opacity(0.56))
            }
            // Today comes last, since its bar covers the ones beside it in a long period.
            if let today = days.lastIndex(where: \.isToday) {
                draw(today, days[today].bytes, DayColour.ink, atLeast: 3)
            }
        }
    }
}
