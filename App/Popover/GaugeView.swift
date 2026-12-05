import LeashCore
import SwiftUI

/// How much is left today: the big number, the bar, and how the day's allowance was worked out. One VoiceOver element.
struct GaugeView: View {
    let digest: PlanDigest
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var wording: Wording { .current }
    private var cut: Bool { digest.isOver && !digest.countOnly }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(wording.bytes(digest.left, rounding: .down))
                    .font(.largeTitle.weight(.semibold))
                    .monospacedDigit()
                Text("left today").foregroundStyle(.secondary)
            }
            ProgressView(value: Double(min(digest.used, digest.limit)), total: Double(max(digest.limit, 1)))
                .tint(cut ? .red : .accentColor)
                .animation(reduceMotion ? nil : .default, value: digest.used)
            HStack {
                Text(digest.usedLine(wording))
                Spacer()
                Text("Resets at midnight")
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            .monospacedDigit()
            if let topUp = digest.topUpLine(wording) {
                Text(topUp).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            } else if let sum = digest.sumLine(wording) {
                Text(sum).font(.callout).foregroundStyle(.secondary).monospacedDigit()
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(digest.gaugeAccessibility(wording))
    }
}
