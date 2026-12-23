import SwiftUI

/// The way into the main window, under a line.
struct OpenLeashFooter<Leading: View>: View {
    let actions: PopoverActions
    @ViewBuilder let leading: () -> Leading

    var body: some View {
        VStack(spacing: 10) {
            Divider()
            HStack {
                leading()
                Spacer()
                Button("Open Leash", action: actions.openMain).keyboardShortcut("o")
            }
            .lightPill()
        }
        .padding([.horizontal, .bottom], PopoverView.inset)
    }
}
