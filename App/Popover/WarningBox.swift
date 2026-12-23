import SwiftUI

/// A box that says what went wrong, what it means and, when there is one, the way out.
struct WarningBox<Action: View>: View {
    let title: String
    let text: String
    @ViewBuilder let action: () -> Action

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .symbolRenderingMode(.palette)
                .foregroundStyle(DayColour.ink, DayColour.field(.low))
                .font(.title3)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).bold()
                Text(text).font(.callout).foregroundStyle(.secondary)
                action().lightPill().padding(.top, 5)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .modifier(Boxed())
    }
}
