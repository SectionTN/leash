import AppKit
import SwiftUI

/// Sits above any state when the saved settings couldn't be read and were moved aside.
struct SettingsUnreadableBanner: View {
    let movedTo: URL

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 6) {
                Text("Leash couldn't read its saved settings").bold()
                Text(
                    "It moved them to \(movedTo.lastPathComponent). Your plan keeps working until you change something."
                )
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([movedTo]) }
            }
        }
        .modifier(Boxed())
    }
}
