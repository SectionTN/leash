import LeashCore
import SwiftUI

/// A page of setup under a scene that fills the top of the window, behind its buttons.
struct SetupPage<Scene: View, Content: View>: View {
    let width: CGFloat
    /// The height of the scene from the top edge of the window.
    let sceneHeight: CGFloat
    @ViewBuilder let scene: () -> Scene
    @ViewBuilder let content: () -> Content

    /// The height of a title bar, which differs between versions of macOS.
    private static var titleBar: CGFloat { NSWindow.frameRect(forContentRect: .zero, styleMask: .titled).height }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear
                .frame(height: sceneHeight - Self.titleBar)
                .background { scene().ignoresSafeArea(.container, edges: .top) }
            content()
        }
        .frame(width: width)
        // The window keeps its title for VoiceOver and the Window menu.
        .toolbar(removing: .title)
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
    }
}

/// A day of its own over a page of setup: the dog looks at a question, or walks once Leash is on.
struct SetupScene: View {
    enum Moment { case asks, walks }

    let moment: Moment
    let now: Date
    @State private var walks = false
    @Environment(\.controlActiveState) private var activity

    /// Without a meter the dog stands in the middle.
    private var stage: DayStage.Style {
        DayStage.Style(
            scale: 0.6, band: 16, icon: 0, sunRise: 112, sunRadius: 28, hills: 54, meter: moment == .walks ? 120 : 0)
    }

    private var day: DayPicture {
        let clock = DayClock.fraction(of: now, calendar: .leash)
        return switch moment {
        case .asks: DayPicture(clock: clock, mood: .room, asks: true, pose: .stand, face: nil)
        case .walks: DayPicture(used: walks ? 0.6 : 0, clock: clock, mood: .room)
        }
    }

    var body: some View {
        DayScene(day: day, stage: stage, playing: activity != .inactive)
            .background { DayField(mood: .room) }
            // The dog leaves its meter when the page opens.
            .onAppear { walks = true }
    }
}
