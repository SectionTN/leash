import LeashCore
import SwiftUI

/// The last screen: where to find Leash, and open at login, on by default the first time and applied when the user clicks Done.
struct SetupDoneView: View {
    /// The icon the menu bar shows right now, so the user looks for what is really there.
    let glyph: MenuBarGlyph
    @Binding var openAtLogin: Bool
    @Binding var wantsNotifications: Bool
    let notifications: SetupNotifications
    let done: (_ openAtLogin: Bool, _ notify: Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Leash is on").font(.title2.bold())
            VStack(alignment: .leading, spacing: 4) {
                Text("Look for \(Image(glyph.rawValue, label: Text("the Leash icon"))) in the menu bar.")
                Text("Click it to see today's data and to allow apps.")
            }
            Toggle(isOn: $openAtLogin) {
                Text("Open Leash at login")
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("Leash keeps counting when the app is closed. Open it at login to see usage in the menu bar.")
            }
            .toggleStyle(.switch)
            Toggle(isOn: $wantsNotifications) {
                Text("Notify me")
                    .frame(maxWidth: .infinity, alignment: .leading)
                switch notifications {
                case .denied:
                    Text("Notifications for Leash are off in System Settings.")
                case .allowed:
                    Text("Choose which alerts you get in Leash Settings.")
                case .undecided:
                    Text(
                        "Get alerts for blocked apps and low data. If you turn this on, macOS will ask when you click Done."
                    )
                }
            }
            .toggleStyle(.switch)
            .disabled(notifications == .denied)
            HStack {
                Spacer()
                Button("Done") { done(openAtLogin, wantsNotifications) }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
            }
        }
    }
}
