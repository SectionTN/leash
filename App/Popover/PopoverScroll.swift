import SwiftUI

/// What a state shows, over its buttons. On a screen too small for both, the content scrolls and the buttons stay in place.
struct PopoverScroll<Content: View, Footer: View>: View {
    /// For a footer without a line of its own. Shows only while something scrolls under it.
    var drawsEdge = false
    @ViewBuilder let content: () -> Content
    @ViewBuilder let footer: () -> Footer
    @State private var scrolls = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) { content() }
                    .padding([.horizontal, .top], PopoverView.padding)
                    .background(ScrollAreaRole(scrolls: scrolls))
            }
            .scrollBounceBehavior(.basedOnSize)
            .onScrollGeometryChange(for: Bool.self) {
                $0.contentSize.height > $0.containerSize.height + 1
            } action: {
                scrolls = $1
            }
            .overlay(alignment: .bottom) {
                if drawsEdge && scrolls { Divider().padding(.horizontal, PopoverView.padding + PopoverView.inset) }
            }
            VStack(alignment: .leading, spacing: 0) { footer() }
                .fixedSize(horizontal: false, vertical: true)
                .padding([.horizontal, .bottom], PopoverView.padding)
        }
    }
}

/// VoiceOver has to step into a scroll area to read it, so one with nothing to scroll is a plain group.
private struct ScrollAreaRole: NSViewRepresentable {
    let scrolls: Bool

    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ view: NSView, context: Context) {
        // The view is in the scroll view only after its first update.
        DispatchQueue.main.async { view.enclosingScrollView?.setAccessibilityRole(scrolls ? .scrollArea : .group) }
    }
}
