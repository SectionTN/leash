import LeashCore
import SwiftUI

struct HistoryTimeline: View {
    let control: FilterControl
    let plan: Plan
    @State private var position = HistoryPosition()
    @State private var loader = HistoryLoader()
    @State private var retry = 0
    #if DEBUG
        @State private var hourly = Demo.screen == .hours
    #else
        @State private var hourly = false
    #endif
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        let now = control.now
        let period = position.period(plan: plan, now: now, calendar: .leash)
        let request = position.request(plan: plan, now: now, calendar: .leash)
        let query = loader.query(
            request, reachable: control.reachable, snapshot: control.snapshot, now: now, retry: retry)
        let state = loader.state(for: request)
        VStack(alignment: .leading, spacing: 0) {
            if position.openDay != nil {
                Button {
                    position.close()
                } label: {
                    Label(periodTitle(period), systemImage: "chevron.left")
                }
                .buttonStyle(.link)
                .accessibilityLabel("Back to the period")
                .keyboardShortcut(.cancelAction)
                .padding(.leading, 20)
                .padding(.top, 12)
            }
            Group {
                switch state {
                case .loading: Loading().id(request)
                case .failed(let reason): failure(reason)
                case .loaded(let data): content(data, period: period)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .toolbar {
            if case .loaded = state {
                ToolbarItem {
                    HistoryExport(control: control, request: request).disabled(query.waitingForSave)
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
                }
            }
        }
        .onChange(of: control.snapshotTime, initial: true) {
            if let snapshot = control.snapshot, let time = control.snapshotTime {
                loader.observe(snapshot, for: plan.id, at: time)
            }
        }
        .task(id: query) {
            guard query.reachable != nil else { return }
            var firstRead = true
            repeat {
                await loader.load(query) {
                    guard query.reachable == true else { return .failure(.unreachable) }
                    return await control.history(request)
                }
                guard let delay = query.refreshDelay(firstRead: firstRead, now: control.now) else { return }
                firstRead = false
                do { try await Task.sleep(for: delay) } catch { return }
            } while !Task.isCancelled
        }
    }

    private func canGoBack(_ state: HistoryLoader.State, period: PlanPeriod) -> Bool {
        guard case .loaded(let data) = state, let first = data.firstHour else { return false }
        return first < period.start && plan.period(before: period, calendar: .leash) != nil
    }

    private func periodTitle(_ period: PlanPeriod) -> String {
        let first = CalendarDay(period.start, calendar: .leash)
        let last = CalendarDay(period.end.addingTimeInterval(-1), calendar: .leash)
        return Wording.current.range(from: first, through: last)
    }

    @ViewBuilder private func content(_ data: UsageHistory, period: PlanPeriod) -> some View {
        let now = control.now
        let snapshot = loader.liveSnapshot(for: plan.id, now: now, calendar: .leash)
        let wording = Wording.current
        if let day = position.openDay {
            let history = DayHistory(
                day: day, plan: plan, history: data, snapshot: snapshot, now: control.now, calendar: .leash)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(history.title(wording)).font(.title2.bold())
                    HistoryChart.Hours(history: history)
                    HistoryRanking(title: history.rankingTitle(wording), rows: history.ranking)
                }
                .padding(20)
            }
        } else {
            let history = PlanHistory(
                plan: plan, period: period, history: data, snapshot: snapshot, now: control.now, calendar: .leash)
            if history.isEmpty {
                ContentUnavailableView(
                    "No history yet", systemImage: "chart.bar",
                    description: Text("History starts on the day you add a data plan."))
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack {
                            Text(history.title(wording)).font(.title2.bold())
                            Spacer()
                            Picker("Group usage by", selection: $hourly) {
                                Text("Days").tag(false)
                                Text("Hours").tag(true)
                            }
                            .labelsHidden().pickerStyle(.segmented).fixedSize()
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            ViewThatFits(in: .horizontal) {
                                HStack(alignment: .firstTextBaseline) { total(history) }
                                VStack(alignment: .leading) { total(history) }
                            }
                            .monospacedDigit()
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(history.totalLine(wording.forVoiceOver))
                            if let line = history.correctionLine(wording) {
                                Text(line).font(.callout).foregroundStyle(.secondary)
                                    .accessibilityLabel(history.correctionLine(wording.forVoiceOver) ?? line)
                            }
                        }
                        if hourly {
                            let request = position.request(plan: plan, now: now, calendar: .leash)
                            HourlyChart(
                                request: request, history: data, now: now, position: $position, days: history.days
                            )
                            .id(request)
                        } else {
                            HistoryChart(history: history, position: $position)
                        }
                        HistoryRanking(title: history.rankingTitle, rows: history.ranking)
                    }
                    .padding(20)
                }
                .id(period.start)
            }
        }
    }

    @ViewBuilder private func total(_ history: PlanHistory) -> some View {
        Text(history.totalFigure(.current)).font(.largeTitle.bold())
        Text(history.totalCaption(.current)).foregroundStyle(.secondary)
    }

    @ViewBuilder private func failure(_ reason: HistoryFailure) -> some View {
        switch reason {
        case .unsupported:
            ContentUnavailableView {
                Label("Reinstall Leash to see history", systemImage: "arrow.down.app")
            } description: {
                Text("The Leash turned on in System Settings is older than this app. Reinstall it in Settings > Setup.")
            } actions: {
                Button("Open Settings…") { openSettings() }
            }
        case .unreachable, .refused:
            ContentUnavailableView {
                Label(
                    reason == .unreachable ? "Leash stopped responding" : "Leash couldn't read its history",
                    systemImage: "exclamationmark.triangle")
            } description: {
                Text(reason == .unreachable ? "History shows again once Leash responds." : "Try again in a moment.")
            } actions: {
                Button("Try Again") { retry += 1 }
            }
        }
    }

    private struct Loading: View {
        @State private var visible = false

        var body: some View {
            Group {
                if visible { ProgressView("Loading history…") }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .task {
                do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
                visible = true
            }
        }
    }
}
