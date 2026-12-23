import LeashCore
import SwiftUI

/// The window under the menu bar icon. It reports itself while open, so the numbers refresh every second.
struct PopoverView: View {
    /// Between the popover and its card.
    static let padding: CGFloat = 6
    /// From the edge of the card to the words and rows under it.
    static let inset: CGFloat = 12
    /// From the edge of the card to a box under it.
    static let boxInset: CGFloat = 7
    /// How the card and the list change height.
    static let resizing = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.42)

    let control: FilterControl
    /// The room under the menu bar. A popover taller than that opens away from its icon.
    let maxHeight: CGFloat
    /// Called for every frame of a change, so the popover grows and shrinks with its content.
    let resize: (CGSize) -> Void
    let close: () -> Void
    let quit: () -> Void
    /// 0 until the first layout, which shows the content as it is.
    @State private var height: CGFloat = 0
    @State private var choosingFor: UUID?
    @State private var chosenApps: Set<AppKey> = []
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Scroll bars that always show, as with a mouse, stand beside the content and get room of their own.
    private var width: CGFloat {
        let bar = NSScroller.scrollerWidth(for: .regular, scrollerStyle: .legacy)
        return (typeSize.isAccessibilitySize ? 400 : 380) + (NSScroller.preferredScrollerStyle == .legacy ? bar : 0)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let id = choosingFor, control.policy(for: id) == .block,
                let plan = control.configuration.plans.first(where: { $0.id == id })
            {
                VStack(alignment: .leading, spacing: 0) {
                    SceneStrip(control: control, actions: actions)
                    PopoverWarnings(control: control)
                    ChooseAppsView(control: control, planID: id, planName: plan.name, chosen: $chosenApps) {
                        choosingFor = nil
                    }
                    .padding(Self.inset)
                }
                .padding(Self.padding)
            } else {
                let status = control.status
                switch status {
                // One branch for both, so a pause keeps the card and the dog walks on it.
                case .onPlan, .paused:
                    OnPlanView(status: status, control: control, actions: actions)
                case .notPlan(let network):
                    NotPlanView(network: network, control: control, actions: actions) { id in
                        chosenApps = []
                        if control.policy(for: id) == .block { choosingFor = id }
                    }.id(network)
                case .loading: CheckingView(checking: false, control: control, actions: actions)
                case .checkingNetwork: CheckingView(checking: true, control: control, actions: actions)
                case .unreachable: UnreachableView(control: control, actions: actions)
                case .setupNeeded: SetupNeededView(control: control, actions: actions)
                case .filterOff, .notConnected, .unidentified:
                    StatusMessageView(status: status, control: control, actions: actions)
                }
            }
        }
        // Past this the content scrolls.
        .frame(maxHeight: maxHeight)
        .frame(width: width, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self, of: \.size.height) { new in
            withAnimation(height == 0 || reduceMotion ? nil : Self.resizing) { height = new }
        }
        .modifier(FollowedHeight(height: height) { resize(CGSize(width: width, height: $0)) })
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { note in
            // A window opened from a menu shortcut comes in front, so the popover gets out of its way.
            if (note.object as? NSWindow)?.styleMask.contains(.titled) == true { close() }
        }
        .onAppear { control.surface(.popover, visible: true) }
        .onDisappear { control.surface(.popover, visible: false) }
    }

    private var actions: PopoverActions {
        PopoverActions(
            openMain: { thenClose { WindowPresenter.show(.main, using: openWindow) } },
            openApps: { filter in
                thenClose { WindowPresenter.show(.main, route: MainRoute(filter: filter), using: openWindow) }
            },
            openSetup: { thenClose { WindowPresenter.show(.setup, using: openWindow) } },
            openSettings: { thenClose { WindowPresenter.showSettings(using: openSettings) } },
            quit: { thenClose(quit) })
    }

    /// The action runs while the popover still holds the click, which macOS needs to bring Leash forward.
    private func thenClose(_ action: () -> Void) {
        action()
        close()
    }
}

/// Passes on every height between two of them. SwiftUI itself reports only the last one.
private struct FollowedHeight: ViewModifier, @MainActor Animatable {
    var height: CGFloat
    let follow: (CGFloat) -> Void

    var animatableData: CGFloat {
        get { height }
        set { height = newValue }
    }

    func body(content: Content) -> some View {
        // Whole points, or the popover trembles under its icon.
        let whole = height.rounded(.up)
        content
            .frame(height: whole > 0 ? whole : nil, alignment: .top)
            .onChange(of: whole) { follow(whole) }
    }
}
