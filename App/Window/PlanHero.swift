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

    private var wording: Wording { .current }

    var body: some View {
        let notice = StateNotice(control: control) { WindowPresenter.show(.setup, using: openWindow) }
        // Today's use is known only for the plan the Mac is on, while Leash responds.
        let digest = plan.flatMap { $0.id == control.currentPlanID ? control.lastDigest : nil }
        let day = picture(notice: notice, digest: digest)
        GeometryReader { hero in
            WindowScene(mood: day.mood, style: measures.style, height: measures.hero) { playing in
                DayScene(day: day, stage: style(for: day, notice: notice, width: hero.size.width), playing: playing)
            } words: {
                Group {
                    if let notice {
                        words(of: notice, digest: digest)
                    } else if let plan, let digest {
                        PeriodReader(control: control, plan: plan) { reading in
                            PeriodDays(control: control, plan: plan) { days in
                                today(digest, reading: reading, days: days)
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

    private func picture(notice: StateNotice?, digest: PlanDigest?) -> DayPicture {
        let clock = DayClock.fraction(of: control.now, calendar: .leash)
        if notice == nil, let digest {
            var day = LeashStatus.onPlan(digest).picture(at: clock)
            // The waves of a new app would cross the bars of the period.
            day.asks = false
            return day
        }
        if notice != nil || plan == nil || control.reachable == nil {
            return control.status.picture(at: clock, before: digest)
        }
        return DayPicture(clock: clock, mood: .noPlan, pose: .sit, face: nil)
    }

    /// Words take the left side, so a dog that doesn't walk the day keeps to the right.
    private func style(for day: DayPicture, notice: StateNotice?, width: Double) -> DayStage.Style {
        if notice != nil { return measures.style(past: 0.6, of: width, scaled: 0.9) }
        // In a small window the note at the right end reaches further down.
        return day.pose == .sit ? measures.style(past: measures.isSmall ? 0.2 : 0.4, of: width) : measures.style
    }

    // MARK: The words

    /// The line the large figure stands on, and a title in its place.
    private func baseline(of size: Double) -> Double { measures.top + size * 0.76 }

    /// Where smaller words start, level with the top of the large figure's digits.
    private func top(_ size: Double) -> Double { baseline(of: measures.number) - (measures.number - size) * 0.705 }

    private var periodSize: Double { measures.isSmall ? 22 : 32 }

    private func today(_ digest: PlanDigest, reading: PeriodReading, days: PlanHistory?) -> some View {
        row(digest.todayFigure(wording)) { isNarrow in
            if let period = digest.periodFigure(wording) {
                VStack(alignment: .leading, spacing: 10) {
                    periodFigure(period, isNarrow: isNarrow)
                    if !measures.isSmall { PeriodBars(history: days) }
                }
                .fixedSize(horizontal: true, vertical: false)
                .standing(on: top(periodSize))
            } else {
                missing(reading).standing(on: top(14))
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
            missing(reading).standing(on: top(14))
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
                    large(figure, linesWrap: linesWrap)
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

    private func large(_ figure: PlanFigure, linesWrap: Bool) -> some View {
        HStack(alignment: .lastTextBaseline, spacing: 13) {
            LargeFigure(bytes: figure.left, size: measures.number).foregroundStyle(DayColour.ink)
                // The room over the digits would reach into the toolbar. Only the width shrinks the figure.
                .fixedSize(horizontal: false, vertical: true)
                .frame(height: measures.number * 0.96, alignment: .bottom)
            VStack(alignment: .leading, spacing: 1) {
                ForEach(figure.lines, id: \.self) { Text($0) }
            }
            .sceneWords()
            .frame(width: linesWrap ? 132 : nil, alignment: .leading)
        }
        .standing(on: baseline(of: measures.number), by: .lastTextBaseline)
        .spoken(figure)
    }

    private func periodFigure(_ figure: PlanFigure, isNarrow: Bool) -> some View {
        let layout =
            isNarrow
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(alignment: .lastTextBaseline, spacing: 8))
        return layout {
            LargeFigure(bytes: figure.left, size: periodSize).foregroundStyle(DayColour.ink)
            Text(figure.lines.joined(separator: " ")).sceneWords()
        }
        .spoken(figure)
    }

    /// Stands in for a figure while it is read, or says why it can't be.
    @ViewBuilder
    private func missing(_ reading: PeriodReading) -> some View {
        if let message = reading.note, reading.source != .offline {
            VStack(alignment: .leading, spacing: 8) {
                Text(message).sceneWords()
                if reading.state == .failed {
                    Button("Try Again") { reading.retry() }.lightPill()
                }
            }
            .frame(maxWidth: 260, alignment: .leading)
        }
    }

    private func words(of notice: StateNotice, digest: PlanDigest?) -> some View {
        func before(_ wording: Wording) -> String {
            digest?.beforePauseLine(wording, isToday: control.snapshotIsToday) ?? ""
        }
        // A pause has the shortest title, so it takes a larger one.
        let isPause = if case .paused = control.status { true } else { false }
        let size = (measures.number * (isPause ? 0.5 : 0.44)).rounded()
        return HStack(alignment: .top, spacing: 0) {
            Color.clear.frame(width: 0, height: measures.hero)
            VStack(alignment: .leading, spacing: 3) {
                Text(notice.title).sceneTitle(size: size).foregroundStyle(DayColour.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityValue(before(wording.forVoiceOver))
                    .help(before(wording))
                Text(notice.text).sceneWords()
                Button(action: notice.action) { PillTitle(title: notice.button) }
                    .inkPill()
                    .controlSize(.large)
                    .padding(.top, 9)
            }
            .standing(on: baseline(of: size))
        }
    }
}

extension View {
    /// Puts a line of the words `y` points under the top of the stack around them.
    fileprivate func standing(on y: Double, by line: VerticalAlignment = .firstTextBaseline) -> some View {
        alignmentGuide(.top) { $0[line] - y }
    }

    /// The smaller words on a scene.
    fileprivate func sceneWords() -> some View {
        font(.system(size: 14, weight: .semibold)).monospacedDigit().fixedSize(horizontal: false, vertical: true)
    }

    /// One element that reads the whole figure, with the numbers behind it in its help tag.
    fileprivate func spoken(_ figure: PlanFigure) -> some View {
        // The shape keeps the ring of VoiceOver on the digits, whose line box is taller.
        accessibilityElement(children: .ignore).accessibilityLabel(figure.spoken).help(figure.help)
            .contentShape(.accessibility, .rect)
    }
}
