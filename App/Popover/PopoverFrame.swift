import SwiftUI

/// The shell of every state but the plan: the header with More, the state's content, and a footer with Open Leash.
struct PopoverFrame<Content: View, Leading: View>: View {
    let title: String
    let subtitle: String
    var busy = false
    let actions: PopoverActions
    @ViewBuilder let content: () -> Content
    @ViewBuilder let leading: () -> Leading

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            PopoverHeader(title: title, subtitle: subtitle) {
                HStack(spacing: 6) {
                    if busy { ProgressView().controlSize(.small) }
                    MoreMenu(actions: actions)
                }
            }
            content().fixedSize(horizontal: false, vertical: true)
            Divider()
            HStack {
                leading()
                Spacer()
                Button("Open Leash", action: actions.openMain).keyboardShortcut("o")
            }
        }
    }
}
