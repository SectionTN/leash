import LeashCore
import SwiftUI

/// The menu bar icon: one template glyph per status, and the label VoiceOver reads for it.
struct MenuBarLabel: View {
    let control: FilterControl

    var body: some View {
        let status = control.status
        Image(status.glyph.rawValue)
            .accessibilityLabel(status.accessibilityLabel(locale: .autoupdatingCurrent))
    }
}
