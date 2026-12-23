import LeashCore
import SwiftUI

/// What History has to show.
enum HistoryPage {
    case loading
    case failed(HistoryFailure)
    case period(PlanHistory, UsageHistory)
    case day(DayHistory)
}

/// The top of History: the data of a period, a day or an hour, over the chart the dog walks on.
struct HistoryHero: View {
    let control: FilterControl
    let plan: Plan
    let page: HistoryPage
    /// The hours the page shows. Another range starts its chart over.
    let request: HistoryRequest
    let measures: WindowMeasures
    @Binding var position: HistoryPosition
    @Binding var isHourly: Bool
    let retry: () -> Void

    @State private var line: HourLine?
    @State private var hour: Int?
    @State private var pointer: CGPoint?
    @Environment(\.openSettings) private var openSettings
    @Environment(\.openWindow) private var openWindow
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.controlActiveState) private var activity
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var wording: Wording { .current }

    /// What the line of the hours is worked out from.
    private struct Hours: Equatable {
        let request: HistoryRequest
        let hours: [HourUsage]
        let currentHour: Date?
    }

    private var hours: Hours? {
        guard isHourly, case .period(_, let history) = page else { return nil }
        return Hours(
            request: request, hours: history.hours,
            currentHour: Calendar.leash.usageHour(containing: control.now)?.start)
    }

    var body: some View {
        let mood = control.picture(of: plan).mood
        GeometryReader { hero in
            WindowScene(mood: mood, style: style, height: measures.hero) { playing in
                scene(mood: mood, playing: playing, width: hero.size.width)
            } words: {
                words
                    .foregroundStyle(contrast == .increased ? DayColour.ink : DayColour.secondary(mood))
                    .padding(.leading, 22)
                    .padding(.trailing, 14)
            }
        }
        .frame(height: measures.hero)
        .accessibilityElement(children: .contain)
        .onChange(of: request) { (line, hour) = (nil, nil) }
        .onChange(of: isHourly) { hour = nil }
        .task(id: hours) {
            guard let hours, case .period(_, let history) = page else { return }
            let now = control.now
            let result = await Task.detached(priority: .userInitiated) {
                HourLine(
                    HourlyHistory(request: hours.request, history: history, now: now, calendar: .leash), now: now,
                    calendar: .leash)
            }.value
            if !Task.isCancelled { line = result }
        }
    }

    // MARK: The scene

    /// The bars stand where the hills would be.
    private var style: DayStage.Style {
        if case .failed = page { return measures.style }
        var flat = measures.style
        flat.hills = 0
        return flat
    }

    @ViewBuilder private func scene(mood: DayMood, playing: Bool, width: Double) -> some View {
        if case .failed(let reason) = page {
            // The dog waits by a meter with a question mark, or sits alone where only the hours are missing.
            let isUnreachable = reason == .unreachable
            DayScene(
                day: DayPicture(
                    clock: DayClock.fraction(of: control.now, calendar: .leash), mood: mood,
                    pose: isUnreachable ? .stand : .sit, face: isUnreachable ? .unknown : nil),
                stage: measures.style(past: 0.6, of: width, scaled: 0.9), playing: playing)
        } else {
            chart(mood: mood, playing: playing, rises: playing && !reduceMotion && DogSettings.shared.walks)
                .id(request)
                .background { DayLand(mood: mood, style: style) }
        }
    }

    @ViewBuilder private func chart(mood: DayMood, playing: Bool, rises: Bool) -> some View {
        switch page {
        case .loading, .failed: Color.clear
        case .day(let day):
            DayChart(history: day, measures: measures, mood: mood, playing: playing, rises: rises)
        case .period(let history, _):
            if !isHourly || history.isEmpty {
                HistoryChart(
                    history: history, measures: measures, mood: mood, playing: playing, rises: rises,
                    position: $position, pointer: $pointer
                )
            } else if let line {
                HourlyChart(
                    line: line, history: history, measures: measures, mood: mood, playing: playing, rises: rises,
                    position: $position, hour: $hour, pointer: $pointer)
            }
        }
    }

    // MARK: The words

    @ViewBuilder private var words: some View {
        switch page {
        case .loading: HistoryLoading().frame(height: measures.hero)
        case .failed(let reason): failure(reason)
        case .day(let day): headline(HistoryHeadline(day: day, wording: wording)) { _ in }
        case .period(let history, _):
            if history.isEmpty {
                notice("No history yet", "History starts on the day you add a data plan.") {}
            } else if isHourly, let line, let hour, line.points.indices.contains(hour) {
                let hour = line.points[hour].hour
                headline(HistoryHeadline(hour: hour, wording: wording)) { place in
                    if place == .beside {
                        Button {
                            position.open(
                                CalendarDay(hour.start, calendar: .leash), in: history.days, byPointer: true)
                        } label: {
                            Text("Show Day").fontWeight(.semibold).padding(.horizontal, 13).frame(height: 28)
                                .onCard(in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(DayColour.ink)
                    }
                    if place == .end { grouping }
                }
            } else {
                headline(
                    HistoryHeadline(history: history, pointed: isHourly ? nil : position.highlighted, wording: wording)
                ) {
                    if $0 == .end { grouping }
                }
            }
        }
    }

    private enum Place { case beside, end }

    /// The figure with its lines, a control beside them, then one at the other end.
    private func headline<Control: View>(
        _ headline: HistoryHeadline, @ViewBuilder control: @escaping (Place) -> Control
    ) -> some View {
        func layout(linesWrap: Bool, isNarrow: Bool) -> some View {
            HStack(alignment: .top, spacing: 0) {
                // Holds the top of the scene, which the figure counts its baseline from.
                Color.clear.frame(width: 0, height: measures.hero)
                HStack(alignment: .lastTextBaseline, spacing: 16) {
                    SceneFigure(
                        figure: LargeFigure(
                            text: headline.figure, bytes: headline.bytes, size: measures.number, rolls: 0.35,
                            playing: activity != .inactive),
                        lines: headline.lines, linesWidth: linesWrap ? 160 : .infinity
                    )
                    .spoken(headline.spoken)
                    .accessibilitySortPriority(2)
                    if !isNarrow { control(.beside).accessibilitySortPriority(1) }
                }
                .standing(on: measures.baseline(of: measures.number), by: .lastTextBaseline)
                Spacer(minLength: 10)
                VStack(alignment: .trailing, spacing: 8) {
                    control(.end).accessibilitySortPriority(1)
                    if isNarrow { control(.beside).accessibilitySortPriority(1) }
                }
                .padding(.top, measures.top)
            }
        }
        return ViewThatFits(in: .horizontal) {
            // In a narrow window the control always has the same place, whatever the figure of the hour.
            if !measures.isNarrow, !measures.isSmall {
                layout(linesWrap: false, isNarrow: false)
                layout(linesWrap: true, isNarrow: false)
            }
            layout(linesWrap: false, isNarrow: true)
            layout(linesWrap: true, isNarrow: true)
        }
    }

    private var grouping: some View {
        Picker("Group usage by", selection: $isHourly) {
            Text("Days").tag(false)
            Text("Hours").tag(true)
        }
        .labelsHidden().pickerStyle(.segmented).fixedSize().tint(DayColour.ink)
    }

    private func notice<Buttons: View>(
        _ title: String, _ text: String, @ViewBuilder buttons: @escaping () -> Buttons
    ) -> some View {
        SceneNotice(
            title: title, text: text, size: (measures.number * 0.44).rounded(), measures: measures, buttons: buttons)
    }

    @ViewBuilder private func failure(_ reason: HistoryFailure) -> some View {
        switch reason {
        case .unsupported:
            notice(
                "Reinstall Leash to see history",
                "The Leash turned on in System Settings is older than this app. Reinstall it in Settings > Setup."
            ) {
                Button {
                    openSettings()
                } label: {
                    PillTitle(title: "Open Settings…")
                }.inkPill()
            }
        case .unreachable:
            notice("Leash stopped responding", "History shows again once Leash responds.") {
                Button(action: retry) { PillTitle(title: "Try Again") }.inkPill()
                Button {
                    WindowPresenter.show(.setup, using: openWindow)
                } label: {
                    PillTitle(title: "Open Setup…")
                }
                .lightPill()
            }
        case .refused:
            notice("Leash couldn't read its history", "Try again in a moment.") {
                Button(action: retry) { PillTitle(title: "Try Again") }.inkPill()
            }
        }
    }
}

/// Waits 300 ms, so a quick read never flashes it.
private struct HistoryLoading: View {
    @State private var visible = false

    var body: some View {
        // An empty group would never start the task.
        ZStack {
            if visible { ProgressView("Loading history…") }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task {
            do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
            visible = true
        }
    }
}
