import LeashCore
import SwiftUI

/// How much is left today: the big number, the bar and when it resets. One VoiceOver element.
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
                Text(digest.leftLine(wording)).foregroundStyle(.secondary).monospacedDigit()
            }
            ProgressView(value: Double(min(digest.used, digest.limit)), total: Double(max(digest.limit, 1)))
                .tint(cut ? .red : .accentColor)
                .animation(reduceMotion ? nil : .default, value: digest.used)
            Text("Resets at midnight").font(.callout).foregroundStyle(.secondary)
            if let topUp = digest.topUpLine(wording) {
                Text(topUp).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .help(digest.sumLine(wording) ?? "")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(digest.gaugeAccessibility(wording))
    }
}
