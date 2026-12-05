import LeashCore
import SwiftUI

/// What stands above the window's content when Leash couldn't read or save its settings, or isn't counting as usual.
struct WindowBanners: View {
    let control: FilterControl
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(spacing: 0) {
            Group {
                if let movedTo = control.setAsideURL {
                    SettingsUnreadableBanner(movedTo: movedTo)
                } else if let problem = control.storeProblem {
                    unreadable(problem)
                }
                if control.saveProblem != nil { SaveFailedBanner() }
                state
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
        }
    }

    /// The same status the popover and the menu bar icon show, so the three can't disagree.
    @ViewBuilder private var state: some View {
        switch control.status {
        case .unreachable:
            WindowBanner(
                symbol: "exclamationmark.triangle", tint: .orange, title: "Leash stopped responding",
                text: "These are your saved rules. Today's use is missing until Leash responds again."
            ) {
                Button("Open Setup…") { WindowPresenter.show(.setup, using: openWindow) }
            }
        case .filterOff:
            WindowBanner(
                symbol: "power", tint: .secondary, title: "Leash is off",
                text: "Leash isn't counting or blocking on any network."
            ) {
                Button("Turn On Leash") { Task { await control.setEnabled(true) } }
            }
        case .setupNeeded:
            WindowBanner(
                symbol: "checklist", tint: .secondary, title: "Finish setting up Leash",
                text: "Nothing is counted or blocked yet."
            ) {
                Button("Continue Setup") { WindowPresenter.show(.setup, using: openWindow) }
            }
        case .paused(let pause):
            WindowBanner(
                symbol: "pause.circle", tint: .secondary, title: Wording.current.pauseTitle(pause),
                text: "Leash isn't counting or blocking. Your carrier still is."
            ) {
                Button("Resume Now") { Task { await control.pause(nil) } }
            }
        case .loading, .checkingNetwork, .notConnected, .unidentified, .notPlan, .onPlan:
            EmptyView()
        }
    }

    /// Settings that couldn't be moved aside are never saved over, so edits made here don't last.
    private func unreadable(_ problem: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange).accessibilityHidden(true)
            Text(problem).fixedSize(horizontal: false, vertical: true)
        }
        .modifier(Boxed())
    }
}

/// A filled box across the window: what is true now, one sentence, and the one way out.
struct WindowBanner<Action: View>: View {
    let symbol: String
    let tint: Color
    let title: String
    let text: String
    @ViewBuilder let action: () -> Action

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).font(.title3).foregroundStyle(tint).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).bold()
                Text(text).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            action()
        }
        .modifier(Boxed())
    }
}
