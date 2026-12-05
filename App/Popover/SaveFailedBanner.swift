import SwiftUI

/// Says the last change was lost, since the sheet or table that made it has already moved on.
struct SaveFailedBanner: View {
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text("Leash couldn't save your last change").bold()
                Text("Try it again. If it keeps happening, check that your disk isn't full.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .modifier(Boxed())
    }
}
