import LeashCore
import SwiftUI

/// The last screen: where to find Leash, and open at login, on by default the first time and applied when the user clicks Done.
struct SetupDoneView: View {
    /// The icon the menu bar shows right now, so the user looks for what is really there.
    let glyph: MenuBarGlyph
    let notify: Bool
    let permissionDenied: Bool
    let done: (_ openAtLogin: Bool, _ notify: Bool) -> Void
    @State private var openAtLogin: Bool
    @State private var wantsNotifications: Bool

    init(
        glyph: MenuBarGlyph, openAtLogin: Bool, notify: Bool, permissionDenied: Bool,
        done: @escaping (Bool, Bool) -> Void
    ) {
        self.glyph = glyph
        self.notify = notify
        self.permissionDenied = permissionDenied
        self.done = done
        _openAtLogin = State(initialValue: openAtLogin)
        _wantsNotifications = State(initialValue: notify)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Leash is on").font(.title2.bold())
            VStack(alignment: .leading, spacing: 4) {
                Text("Look for \(Image(glyph.rawValue, label: Text("the Leash icon"))) in the menu bar.")
                Text("Click it to see today's data and to allow apps.")
            }
            Toggle(isOn: $openAtLogin) {
                Text("Open Leash at login")
                Text(
                    "Leash keeps limiting data when its app isn't open. Keeping it in the menu bar lets you change things."
                )
            }
            .toggleStyle(.switch)
            Toggle(isOn: $wantsNotifications) {
                Text("Notify me")
                if permissionDenied {
                    Text("Notifications for Leash are off in System Settings.")
                } else {
                    Text("When a new app is blocked or today's data runs low. macOS will ask for permission.")
                }
            }
            .toggleStyle(.switch)
            .disabled(permissionDenied)
            .onChange(of: notify) { _, value in wantsNotifications = value }
            HStack {
                Spacer()
                Button("Done") { done(openAtLogin, wantsNotifications) }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
            }
        }
    }
}
