import SwiftUI

/// Our own filled box: the secondary fill, and a separator edge when Increase Contrast is on. Never a material.
struct Boxed: ViewModifier {
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        content
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.fill.secondary, in: .rect(cornerRadius: 8))
            .overlay {
                if contrast == .increased { RoundedRectangle(cornerRadius: 8).stroke(.separator) }
            }
    }
}
