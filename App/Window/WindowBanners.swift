import SwiftUI

/// What stands above the window's content when Leash couldn't read or save its settings, or an update waits.
struct WindowWarnings: View {
    let control: FilterControl

    private var shows: Bool {
        control.setAsideURL != nil || control.storeProblem != nil || control.saveProblem != nil
    }

    var body: some View {
        if shows {
            VStack(spacing: 10) {
                if let movedTo = control.setAsideURL {
                    SettingsUnreadableBanner(movedTo: movedTo, isWide: true)
                } else if let problem = control.storeProblem {
                    // Settings that couldn't be moved aside are never saved over, so edits made here don't last.
                    WarningBox(text: problem, isWide: true) {}
                }
                if control.saveProblem != nil { SaveFailedBanner(isWide: true) }
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
        }
        #if DIRECT
            Group {
                UpdateBanner(isWide: true)
                AutomaticChecksBanner(control: control, isWide: true)
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
        #endif
    }
}

/// Why Leash isn't counting as usual, under the scene of History, which says it only with its colour.
struct StateBanner: View {
    let control: FilterControl
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        if let notice = StateNotice(
            control: control, openSetup: { WindowPresenter.show(.setup, using: openWindow) })
        {
            HStack(spacing: 10) {
                Image(systemName: notice.symbol).font(.title3).foregroundStyle(notice.tint).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(notice.title).bold()
                    Text(notice.text).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 12)
                Button(notice.button, action: notice.action)
            }
            .modifier(Boxed())
            .padding(.horizontal, 18)
            .padding(.top, 12)
        }
    }
}
