import SwiftUI

/// The fields of a plan's sheet. On a screen too low for them they scroll under a line, and the buttons stay in place.
struct PlanSheetForm<Content: View>: View {
    @ViewBuilder let content: () -> Content
    @State private var scrolls = false

    var body: some View {
        Form { content() }
            .formStyle(.grouped)
            .textFieldStyle(.roundedBorder)
            .scrollContentBackground(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            // Two networks fit on any other screen, and more of them scroll.
            .frame(maxHeight: 470)
            .onScrollGeometryChange(for: Bool.self) {
                $0.contentSize.height > $0.containerSize.height + 1
            } action: {
                scrolls = $1
            }
            .overlay(alignment: .bottom) { if scrolls { Divider() } }
            .padding(.bottom, scrolls ? 14 : 0)
    }
}

extension View {
    /// The width of a plan's sheet, and never more height than the screen has under the toolbar it hangs from.
    func planSheetSize() -> some View {
        frame(maxHeight: ScreenRoom.height - 60)
            .frame(width: PlanStrip.sheetWidth)
            .fixedSize(horizontal: false, vertical: true)
            .keepsWindowOnScreen()
    }
}
