import SwiftUI

/// The shell of every state without a plan: its content, then a footer with Open Leash.
struct PopoverFrame<Content: View, Leading: View>: View {
    let actions: PopoverActions
    @ViewBuilder let content: () -> Content
    @ViewBuilder let leading: () -> Leading

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content()
            VStack(spacing: 10) {
                Divider()
                HStack {
                    leading()
                    Spacer()
                    Button("Open Leash", action: actions.openMain).keyboardShortcut("o")
                }
                .lightPill()
            }
            .padding(.top, 16)
            .padding([.horizontal, .bottom], PopoverView.inset)
        }
    }
}

extension PopoverFrame where Leading == EmptyView {
    init(actions: PopoverActions, @ViewBuilder content: @escaping () -> Content) {
        self.init(actions: actions, content: content) { EmptyView() }
    }
}
