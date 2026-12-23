import LeashCore
import SwiftUI

/// A scene across the top of the window, edge to edge under the toolbar and on behind the sidebar, with words over it.
/// The view around it ignores the top safe area and turns on `sceneUnderToolbar`.
struct WindowScene<Scene: View, Words: View>: View {
    let mood: DayMood
    /// The size of the hills and the ground, which run on behind the sidebar.
    let style: DayStage.Style
    let height: Double
    /// Called with false while the window is in the background, where nothing moves.
    @ViewBuilder let scene: (_ playing: Bool) -> Scene
    @ViewBuilder let words: () -> Words
    @Environment(\.controlActiveState) private var activity

    var body: some View {
        // The scene keeps its place when there is nothing to say.
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .overlay(alignment: .topLeading) { words().foregroundStyle(DayColour.ink) }
            .background { scene(activity != .inactive) }
            .background { DayField(mood: mood) }
            // The sidebar's copy is mirrored, so it holds no day.
            .background { DayLand(mood: mood, style: style).modifier(BehindSidebar()) }
            // The scene looks the same in dark mode, so its controls are the light ones.
            .environment(\.colorScheme, .light)
    }
}

/// Runs a scene on behind a sidebar that lets it through. Before macOS 26 the scene ends at the sidebar.
private struct BehindSidebar: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26, *) {
            content.backgroundExtensionEffect()
        } else {
            content
        }
    }
}

extension View {
    /// Shows a scene through the toolbar, with the title and the controls in their light colours while it does.
    func sceneUnderToolbar(_ isOn: Bool) -> some View {
        toolbarBackgroundVisibility(isOn ? .hidden : .automatic, for: .windowToolbar)
            .background { TitleBarColours(isLight: isOn).accessibilityHidden(true) }
    }
}

/// `toolbarColorScheme` leaves the window's title and the search field dark, so the title bar takes the light look.
private struct TitleBarColours: NSViewRepresentable {
    let isLight: Bool

    func makeNSView(context: Context) -> TitleBarView { TitleBarView() }

    func updateNSView(_ view: TitleBarView, context: Context) { view.isLight = isLight }

    final class TitleBarView: NSView {
        var isLight = false {
            didSet { if isLight != oldValue { apply() } }
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            apply()
        }

        private func apply() {
            // The title bar holds the close button, the title and the toolbar.
            let bar = window?.standardWindowButton(.closeButton)?.superview
            bar?.appearance = isLight ? NSAppearance(named: .aqua) : nil
        }
    }
}
