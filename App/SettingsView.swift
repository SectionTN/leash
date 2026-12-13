import SwiftUI

/// The standard Settings window. Every control applies at once.
struct SettingsView: View {
    let control: FilterControl
    let notifier: Notifier

    var body: some View {
        TabView {
            Tab("General", systemImage: "gearshape") { GeneralSettingsView(control: control) }
            Tab("Notifications", systemImage: "bell") { NotificationsSettingsView(notifier: notifier) }
            Tab("Setup", systemImage: "checklist") { SetupSettingsView(control: control) }
        }
        .frame(width: 460)
        .onAppear { control.surface(.settings, visible: true) }
        .onDisappear { control.surface(.settings, visible: false) }
    }
}
