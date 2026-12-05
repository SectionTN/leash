import SwiftUI

/// The standard Settings window. Every control applies at once.
struct SettingsView: View {
    let control: FilterControl

    var body: some View {
        TabView {
            Tab("General", systemImage: "gearshape") { GeneralSettingsView() }
            Tab("Setup", systemImage: "checklist") { SetupSettingsView(control: control) }
        }
        .frame(width: 460)
    }
}
