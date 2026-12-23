import SwiftUI

/// A box that says what went wrong, what it means and, when there is one, the way out.
struct WarningBox<Action: View>: View {
    var title = ""
    let text: String
    /// In a window the way out stands beside the words, and the box takes the colour of its mark.
    var isWide = false
    @ViewBuilder let action: () -> Action

    var body: some View {
        HStack(alignment: isWide ? .center : .top, spacing: isWide ? 12 : 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .symbolRenderingMode(.palette)
                .foregroundStyle(DayColour.ink, DayColour.field(.low))
                .font(.title3)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                if !title.isEmpty { Text(title).bold() }
                Text(text).font(.callout).foregroundStyle(.secondary)
                if !isWide { action().lightPill().padding(.top, 5) }
            }
            .fixedSize(horizontal: false, vertical: true)
            if isWide {
                Spacer(minLength: 12)
                action().lightPill()
            }
        }
        .modifier(Boxed(tint: isWide ? DayColour.field(.low).opacity(0.12) : nil))
    }
}
