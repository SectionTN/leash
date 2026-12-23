import SwiftUI

/// The shell of every state without a plan: its content, then a footer with Open Leash.
struct PopoverFrame<Content: View, Leading: View>: View {
    let actions: PopoverActions
    @ViewBuilder let content: () -> Content
    @ViewBuilder let leading: () -> Leading

    var body: some View {
        PopoverScroll {
            VStack(alignment: .leading, spacing: 0) { content() }.padding(.bottom, 16)
        } footer: {
            OpenLeashFooter(actions: actions, leading: leading)
        }
    }
}

extension PopoverFrame where Leading == EmptyView {
    init(actions: PopoverActions, @ViewBuilder content: @escaping () -> Content) {
        self.init(actions: actions, content: content) { EmptyView() }
    }
}
