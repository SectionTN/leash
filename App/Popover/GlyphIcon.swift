import LeashCore
import SwiftUI

/// A menu bar glyph drawn large, dimmed, for a centred state.
struct GlyphIcon: View {
    let glyph: MenuBarGlyph

    var body: some View {
        Image(glyph.rawValue).resizable().scaledToFit().frame(width: 44, height: 44).foregroundStyle(.secondary)
            .accessibilityHidden(true)
    }
}
