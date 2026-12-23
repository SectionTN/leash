import LeashCore
import SwiftUI

/// The top of a plan's page: what is left, or why Leash isn't counting, over today's scene.
struct PlanHero: View {
    let control: FilterControl
    /// Nil until the first plan is added.
    let plan: Plan?
    let measures: WindowMeasures
    @Environment(\.openWindow) private var openWindow
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.controlActiveState) private var activity

    private var wording: Wording { .current }
    private var playing: Bool { activity != .inactive }

    var body: some View {
        let notice = StateNotice(control: control) { WindowPresenter.show(.setup, using: openWindow) }
        // Today's use is known only for the plan the Mac is on, while Leash responds.
        let digest = plan.flatMap { $0.id == control.currentPlanID ? control.lastDigest : nil }
        let day = control.picture(of: plan)
        GeometryReader { hero in
            WindowScene(mood: day.mood, style: measures.style, height: measures.hero) { playing in
                DayScene(day: day, stage: style(for: day, notice: notice, width: hero.size.width), playing: playing)
            } words: {
                Group {
                    if let notice {
                        words(of: notice, digest: digest)
                    } else if let plan, let digest {
                        PeriodReader(control: control, plan: plan) { reading in
                            // The bar of a one day period would only repeat the large figure.
                            if measures.isSmall || plan.periodDays == 1 {
                                today(digest, reading: reading, days: .unavailable)
                            } else {
                                PeriodDaysReader(control: control, plan: plan) { days in
                                    today(digest, reading: reading, days: days)
                                }
                            }
                        }
                    } else if let plan {
                        PeriodReader(control: control, plan: plan) { saved(plan, reading: $0) }
                    }
                }
                .foregroundStyle(contrast == .increased ? DayColour.ink : DayColour.secondary(day.mood))
                .padding(.leading, 22)
                .padding(.trailing, 18)
            }
        }
        .frame(height: measures.hero)
        .accessibilityElement(children: .contain)
    }

    // MARK: The scene

    /// Words take the left side, so a dog that doesn't walk the day keeps to the right.
    private func style(for day: DayPicture, notice: StateNotice?, width: Double) -> DayStage.Style {
        if notice != nil { return measures.style(past: 0.6, of: width, scaled: 0.9) }
        // In a small window the note at the right end reaches further down.
        return day.pose == .sit ? measures.style(past: measures.isSmall ? 0.2 : 0.4, of: width) : measures.style
    }

    // MARK: The words

    /// Where smaller words start, level with the top of the large figure's digits.
    private func top(_ size: Double) -> Double {
        measures.baseline(of: measures.number) - (measures.number - size) * 0.705
    }

    private func today(_ digest: PlanDigest, reading: PeriodReading, days: PeriodDays) -> some View {
        row(digest.todayFigure(wording)) { isNarrow in
            if let period = digest.periodFigure(wording) {
                VStack(alignment: .leading, spacing: 10) {
                    periodFigure(period, isNarrow: isNarrow)
                    PeriodBars(days: days, isNarrow: isNarrow)
                }
                .fixedSize(horizontal: true, vertical: false)
                .standing(on: top(measures.secondNumber))
            } else {
                missing(digest.plan, reading: reading).standing(on: top(14))
            }
        }
    }

    /// A plan the Mac isn't on: its period, and when today's use shows.
    @ViewBuilder
    private func saved(_ plan: Plan, reading: PeriodReading) -> some View {
        let figure = reading.saved?.figure(for: plan, on: control.now, wording: wording)
        row(figure) { isNarrow in
            // The other states say why the figures are missing.
            if control.reachable == true {
                Text("Today's use shows when your Mac is on this data plan's network.")
                    .sceneWords()
                    .frame(width: isNarrow ? 136 : 192, alignment: .leading)
                    .standing(on: top(14))
            }
        } missing: {
            missing(plan, reading: reading).standing(on: top(14))
        }
    }

    /// The large figure with its lines, then `beside` at the other end. The lines wrap before the figure shrinks.
    private func row<Beside: View, Missing: View>(
        _ figure: PlanFigure?, @ViewBuilder beside: @escaping (_ isNarrow: Bool) -> Beside,
        @ViewBuilder missing: @escaping () -> Missing = { EmptyView() }
    ) -> some View {
        func layout(linesWrap: Bool, isNarrow: Bool) -> some View {
            HStack(alignment: .top, spacing: 0) {
                // Holds the top of the scene, which the others count their baselines from.
                Color.clear.frame(width: 0, height: measures.hero)
                if let figure {
                    SceneFigure(
                        figure: LargeFigure(left: figure.left, size: measures.number, playing: playing),
                        lines: figure.lines,
                        linesWidth: linesWrap ? 132 : .infinity
                    )
                    .standing(on: measures.baseline(of: measures.number), by: .lastTextBaseline)
                    .spoken(figure.spoken, help: figure.help)
                } else {
                    missing()
                }
                Spacer(minLength: 16)
                beside(isNarrow)
            }
        }
        return ViewThatFits(in: .horizontal) {
            layout(linesWrap: false, isNarrow: false)
            layout(linesWrap: false, isNarrow: true)
            layout(linesWrap: true, isNarrow: true)
        }
    }

    private func periodFigure(_ figure: PlanFigure, isNarrow: Bool) -> some View {
        let layout =
            isNarrow
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(alignment: .lastTextBaseline, spacing: 8))
        return layout {
            LargeFigure(left: figure.left, size: measures.secondNumber, playing: playing).foregroundStyle(DayColour.ink)
            Text(figure.lines.joined(separator: " ")).sceneWords()
        }
        .spoken(figure.spoken, help: figure.help)
    }

    /// Stands in for a figure while it is read, or says why it can't be. The renewal is known without the read.
    private func missing(_ plan: Plan, reading: PeriodReading) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            if let message = reading.note, reading.source != .offline { Text(message).sceneWords() }
            Text(wording.renewalLine(plan, on: control.now)).sceneWords()
            if reading.state == .failed {
                Button("Try Again") { reading.retry() }.lightPill().padding(.top, 7)
            }
        }
        .frame(maxWidth: 260, alignment: .leading)
    }

    private func words(of notice: StateNotice, digest: PlanDigest?) -> some View {
        func before(_ wording: Wording) -> String {
            digest?.beforePauseLine(wording, isToday: control.snapshotIsToday) ?? ""
        }
        // A pause has the shortest title, so it takes a larger one.
        let isPause = if case .paused = control.status { true } else { false }
        let size = (measures.number * (isPause ? 0.5 : 0.44)).rounded()
        return SceneNotice(
            title: notice.title, text: notice.text, size: size, measures: measures, help: before(wording),
            spokenHelp: before(wording.forVoiceOver)
        ) {
            Button(action: notice.action) { PillTitle(title: notice.button) }.inkPill()
        }
    }
}
