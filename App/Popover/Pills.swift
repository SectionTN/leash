import SwiftUI

extension View {
    /// A standard prominent button as an ink capsule, or a white one in dark mode. `disabled` goes after it.
    /// Before macOS 26 a white button is grey in dark mode, so it has Leash's green there.
    func inkPill() -> some View { modifier(InkPill()) }

    /// A standard bordered button or menu as a capsule.
    func lightPill() -> some View { buttonStyle(.bordered).buttonBorderShape(.capsule) }

    /// A menu that shows its label and nothing else.
    func labelMenu() -> some View { menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize() }

    /// The white under the label of a menu on a card, where a bordered one is grey whatever its tint.
    func onCard(in shape: some Shape) -> some View {
        background(.white.opacity(0.42), in: shape).contentShape(shape)
    }
}

private struct InkPill: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    /// A window in the background draws the button grey, where the title has the usual colour.
    @Environment(\.appearsActive) private var active
    @Environment(\.isEnabled) private var enabled

    /// The tint of a button, or nil for the accent colour, and the colour of its title.
    private var colours: (tint: Color?, title: Color) {
        guard scheme == .dark else { return (DayColour.ink, .white) }
        if #available(macOS 26, *) { return (.white, DayColour.ink) }
        return (nil, .white)
    }

    func body(content: Content) -> some View {
        content
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .tint(colours.tint)
            // A button that is off is grey too, where a white title is lost.
            .foregroundStyle(active && enabled ? colours.title : .primary)
    }
}

/// The title of a button on or under a card, which makes a large button this tall.
struct PillTitle: View {
    let title: String
    var height: CGFloat = 32

    var body: some View {
        // A large button adds 6 points above and below its title.
        Text(title).bold().frame(minHeight: height - 12)
    }
}
