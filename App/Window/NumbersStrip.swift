import LeashCore
import SwiftUI

/// Today's usage comes from the connected network. Other plans show their saved period.
struct NumbersStrip: View {
    /// Today on this plan, nil when the Mac isn't on it.
    let digest: PlanDigest?
    let plan: Plan
    let reading: PeriodReading
    let renewal: PlanFigure
    /// Explains when today's figures will be available.
    let note: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var wording: Wording { .current }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 24) {
                if let digest {
                    let stopped = digest.isOver && !digest.countOnly
                    block("Today", digest.todayFigure(wording), tint: stopped ? .red : .accentColor)
                }
                if let period = digest?.periodFigure(wording) ?? reading.saved?.figure(for: plan, wording: wording) {
                    block("This period", period, tint: .accentColor)
                } else if let message = reading.note, reading.source != .offline {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("This period").font(.subheadline.weight(.semibold))
                        Text(message).font(.callout)
                        if reading.state == .failed {
                            Button("Try Again") { reading.retry() }.buttonStyle(.link)
                        }
                    }
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                block("Renews", renewal, tint: .accentColor)
            }
            if digest == nil, let note {
                Label(note, systemImage: "info.circle")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func block(_ title: String, _ figure: PlanFigure, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            Text(figure.value).font(.title2.weight(.bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
            // A block without a bar keeps the bar's height, so the lines under the figures stay level.
            ProgressView(value: figure.fraction ?? 0)
                .tint(tint)
                .opacity(figure.fraction == nil ? 0 : 1)
                .animation(reduceMotion ? nil : .default, value: figure.fraction)
            Text(figure.caption).font(.callout).foregroundStyle(.secondary).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(figure.spoken)
    }
}
