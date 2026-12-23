import AppKit
import SwiftUI

/// Shows in any state when the saved settings couldn't be read and were moved aside.
struct SettingsUnreadableBanner: View {
    let movedTo: URL

    var body: some View {
        WarningBox(
            title: "Leash couldn't read its saved settings",
            text: "It moved them to \(movedTo.lastPathComponent). Leash keeps working until you change something."
        ) {
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([movedTo]) }
        }
    }
}
