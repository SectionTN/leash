import LeashCore
import SwiftUI

/// The standard Settings window. Every control applies at once.
struct SettingsView: View {
    let control: FilterControl
    let notifier: Notifier

    var body: some View {
        @Bindable var requests = WindowRequests.shared
        TabView(selection: $requests.settingsTab) {
            Tab("General", systemImage: "gearshape", value: WindowRequests.SettingsTab.general) {
                GeneralSettingsView(control: control)
            }
            Tab(
                "Appearance", image: MenuBarGlyph.counting.rawValue, value: WindowRequests.SettingsTab.appearance
            ) {
                AppearanceSettingsView(control: control)
            }
            Tab("Notifications", systemImage: "bell", value: WindowRequests.SettingsTab.notifications) {
                NotificationsSettingsView(notifier: notifier)
            }
            Tab("Setup", systemImage: "checklist", value: WindowRequests.SettingsTab.setup) {
                SetupSettingsView(control: control)
            }
        }
        .frame(width: 460)
        .onAppear { control.surface(.settings, visible: true) }
        .onDisappear { control.surface(.settings, visible: false) }
    }
}
