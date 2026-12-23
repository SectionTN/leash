import SwiftUI

/// Says the last change was lost, since the sheet or table that made it has already moved on.
struct SaveFailedBanner: View {
    var isWide = false

    var body: some View {
        WarningBox(
            title: "Leash couldn't save your last change",
            text: "Try it again. If it keeps happening, check that your disk isn't full.",
            isWide: isWide
        ) {}
    }
}
