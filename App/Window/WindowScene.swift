import LeashCore
import SwiftUI

/// The room a page with a scene has.
struct PageRoom {
    let width: Double
    /// Height of the whole window.
    let height: Double
    /// Height of the toolbar the scene starts under. 0 when the scene runs on behind it.
    let toolbar: Double
}

/// A page with a scene at its top. On macOS 26 the scene runs on behind the toolbar and the sidebar.
/// Before that it starts under a standard toolbar and ends at the sidebar.
struct ScenePage<Content: View>: View {
    @ViewBuilder let content: (PageRoom) -> Content

    var body: some View {
        // The page's own minimum is the window's, whatever its words ask for.
        GeometryReader { page in
            let toolbar = page.safeAreaInsets.top
            let height = page.size.height + toolbar
            if #available(macOS 26, *) {
                content(PageRoom(width: page.size.width, height: height, toolbar: 0))
                    .ignoresSafeArea(.container, edges: .top)
            } else {
                content(PageRoom(width: page.size.width, height: height, toolbar: toolbar))
            }
        }
    }
}

/// A scene across the top of a page, with words over it.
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
    /// Clears the toolbar over a scene that runs on behind it, and gives its title the light look.
    @ViewBuilder func toolbarOverScene(_ isOn: Bool) -> some View {
        if #available(macOS 26, *) {
            toolbarBackgroundVisibility(isOn ? .hidden : .automatic, for: .windowToolbar)
                .background { TitleBarColours(isLight: isOn).accessibilityHidden(true) }
        } else {
            self
        }
    }

    /// The light look for a control of the toolbar over a scene.
    @ViewBuilder func inToolbarOverScene() -> some View {
        if #available(macOS 26, *) { environment(\.colorScheme, .light) } else { self }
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
