import LeashCore
import SwiftUI

/// One plan's history: a period by day or by hour, or one day of it, with the apps that used the most.
struct HistoryTimeline: View {
    let control: FilterControl
    let plan: Plan
    let measures: WindowMeasures
    @State private var position = HistoryPosition()
    @State private var loader = HistoryLoader()
    @State private var cache = PlanHistoryCache()
    @State private var retry = 0
    #if DEBUG
        @State private var isHourly = Demo.screen == .hours
    #else
        @State private var isHourly = false
    #endif
    @Environment(\.controlActiveState) private var activity

    private var wording: Wording { .current }

    var body: some View {
        let now = control.now
        let period = position.period(plan: plan, now: now, calendar: .leash)
        let request = position.request(plan: plan, now: now, calendar: .leash)
        let query = loader.query(
            request, reachable: control.reachable, snapshot: control.snapshot, now: now, retry: retry)
        let reading = HistoryReading(query: query, inFront: activity != .inactive)
        let state = loader.state(for: request)
        let page = page(state, period: period)
        VStack(spacing: 0) {
            HistoryHero(
                control: control, plan: plan, page: page, request: request, measures: measures, position: $position,
                isHourly: $isHourly, retry: { retry += 1 })
            ScrollView {
                VStack(spacing: 0) {
                    WindowWarnings(control: control)
                    // A failed read already says on the scene that Leash stopped responding.
                    if state != .failed(.unreachable) { StateBanner(control: control) }
                    ranking(page)
                }
            }
            // Another period or an open day starts at the top of its list.
            .id(request)
        }
        .navigationTitle(position.openDay.map(wording.day) ?? "History")
        .toolbar {
            if position.openDay != nil {
                ToolbarItem(placement: .navigation) {
                    Button {
                        position.close()
                    } label: {
                        Label("Back to the period", systemImage: "chevron.left")
                            .labelStyle(BackLabel(title: periodTitle(period)))
                    }
                    .inToolbarOverScene()
                    .keyboardShortcut(.cancelAction)
                }
            }
            if case .loaded = state {
                ToolbarItem {
                    HistoryExport(control: control, request: request).disabled(query.waitingForSave)
                        .inToolbarOverScene()
                }
            }
            if position.openDay == nil {
                ToolbarItem {
                    ControlGroup {
                        Button("Previous period", systemImage: "chevron.left") {
                            position.previous(plan: plan, now: now, calendar: .leash)
                        }
                        .disabled(!canGoBack(state, period: period))
                        Button("Next period", systemImage: "chevron.right") {
                            position.next(plan: plan, now: now, calendar: .leash)
                        }
                        .disabled(period == plan.period(containing: now, calendar: .leash))
                    }
                    .labelStyle(.iconOnly)
                    .inToolbarOverScene()
                }
            }
        }
        .onChange(of: control.snapshotTime, initial: true) {
            if let snapshot = control.snapshot, let time = control.snapshotTime {
                loader.observe(snapshot, for: plan.id, at: time)
            }
        }
        .task(id: reading) { await loader.follow(query, control: control, inFront: reading.inFront) }
    }

    private func page(_ state: HistoryLoader.State, period: PlanPeriod) -> HistoryPage {
        switch state {
        case .loading: return .loading
        case .failed(let reason): return .failed(reason)
        case .loaded(let hours):
            let now = control.now
            let snapshot = loader.liveSnapshot(for: plan.id, now: now, calendar: .leash)
            if let day = position.openDay {
                return .day(
                    DayHistory(day: day, plan: plan, history: hours, snapshot: snapshot, now: now, calendar: .leash))
            }
            let history = cache.history(
                plan: plan, period: period, hours: hours, snapshot: snapshot, now: now, calendar: .leash)
            return .period(history, hours)
        }
    }

    @ViewBuilder private func ranking(_ page: HistoryPage) -> some View {
        switch page {
        case .loading, .failed: EmptyView()
        case .day(let day):
            HistoryRanking(
                title: day.rankingTitle(wording), ranking: day.ranking, notes: rest(day.ranking))
        case .period(let history, _):
            if !history.isEmpty {
                HistoryRanking(
                    title: history.rankingTitle, ranking: history.ranking,
                    notes: rest(history.ranking)
                        + (isHourly ? [.init(text: "Saved hourly traffic excludes carrier corrections.")] : [])
                        + correction(history))
            }
        }
    }

    private func rest(_ ranking: Ranking) -> [HistoryRanking.Note] {
        ranking.restLine(wording).map { [.init(text: $0, spoken: ranking.restLine(wording.forVoiceOver))] } ?? []
    }

    private func correction(_ history: PlanHistory) -> [HistoryRanking.Note] {
        history.correctionLine(wording).map {
            [.init(text: $0, spoken: history.correctionLine(wording.forVoiceOver))]
        } ?? []
    }

    private func canGoBack(_ state: HistoryLoader.State, period: PlanPeriod) -> Bool {
        guard case .loaded(let data) = state, let first = data.firstHour else { return false }
        return first < period.start && plan.period(before: period, calendar: .leash) != nil
    }

    /// The toolbar names a button after its label, so the label says what the button does and shows the dates.
    private struct BackLabel: LabelStyle {
        let title: String

        func makeBody(configuration: Configuration) -> some View {
            HStack(spacing: 5) {
                configuration.icon
                Text(title)
            }
        }
    }

    private func periodTitle(_ period: PlanPeriod) -> String {
        let first = CalendarDay(period.start, calendar: .leash)
        let last = CalendarDay(period.end.addingTimeInterval(-1), calendar: .leash)
        return wording.range(from: first, through: last)
    }
}
