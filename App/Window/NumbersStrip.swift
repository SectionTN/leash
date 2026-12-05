import LeashCore
import SwiftUI

/// A plan's three figures: today, this period and the renewal. Off the plan's network only the renewal is known.
struct NumbersStrip: View {
    /// Today on this plan, nil when the Mac isn't on it.
    let digest: PlanDigest?
    let renewal: PlanFigure
    /// Stands where today's figures would be, when their absence needs a word.
    let note: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var wording: Wording { .current }

    var body: some View {
        Grid(alignment: .topLeading, horizontalSpacing: 24, verticalSpacing: 0) {
            GridRow {
                if let digest {
                    let stopped = digest.isOver && !digest.countOnly
                    block("Today", digest.todayFigure(wording), tint: stopped ? .red : .accentColor)
                    if let period = digest.periodFigure(wording) {
                        block("This period", period, tint: .accentColor)
                    } else {
                        Color.clear.gridCellUnsizedAxes(.vertical)
                    }
                } else {
                    Text(note ?? "")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .gridCellColumns(2)
                        .gridCellAnchor(.leading)
                }
                block("Renews", renewal, tint: .accentColor)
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
            Text(figure.caption).font(.callout).foregroundStyle(.secondary).monospacedDigit().lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(figure.spoken)
    }
}
