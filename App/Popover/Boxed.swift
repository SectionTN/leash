import SwiftUI

/// A white box, lighter than its surroundings in dark mode, with a darker edge when Increase Contrast is on. Never a material.
struct Boxed: ViewModifier {
    var horizontal: CGFloat = 11
    var vertical: CGFloat = 11
    /// Colours the box in place of the white.
    var tint: Color?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    private static let shape = RoundedRectangle(cornerRadius: 15, style: .continuous)

    func body(content: Content) -> some View {
        let isDark = scheme == .dark
        content
            .padding(.horizontal, horizontal)
            .padding(.vertical, vertical)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                Self.shape.fill(tint ?? .white.opacity(isDark ? 0.08 : 1))
                    .shadow(color: DayColour.ink.opacity(isDark || tint != nil ? 0 : 0.08), radius: 5, y: 3)
            }
            .overlay {
                Self.shape.strokeBorder(.primary.opacity(contrast == .increased ? 0.5 : 0.1), lineWidth: 0.5)
            }
    }
}
