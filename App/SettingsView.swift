import SwiftUI

/// The standard Settings window. Every control applies at once.
struct SettingsView: View {
    var body: some View {
        TabView {
            Tab("General", systemImage: "gearshape") { GeneralSettingsView() }
        }
        .frame(width: 460)
    }
}
