import LeashCore
import SwiftUI

/// The last screen: where to find Leash and its switches, applied when the user clicks Done.
struct SetupDoneView: View {
    /// The icon the menu bar shows right now, so the user looks for what is really there.
    let glyph: MenuBarGlyph
    @Binding var openAtLogin: Bool
    @Binding var wantsNotifications: Bool
    let notifications: SetupNotifications
    /// The automatic update check switch, nil in the App Store build.
    var checksForUpdates: Binding<Bool>?
    let done: (_ openAtLogin: Bool, _ notify: Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Leash is on").sceneTitle(size: 36).accessibilityAddTraits(.isHeader)
                Text("Click \(icon) in the menu bar to see today's data and to allow apps.")
                    .font(.system(size: 14))
                    .lineSpacing(4)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            switches.toggleStyle(.switch).modifier(Boxed(vertical: 12))
            HStack {
                Spacer()
                Button("Done") { done(openAtLogin, wantsNotifications) }
                    .keyboardShortcut(.defaultAction)
                    .inkPill()
                    .controlSize(.large)
            }
        }
    }

    /// The middle of the image stands in the middle of the letters.
    private var icon: Text {
        Text(Image(glyph.rawValue, label: Text("the Leash icon"))).foregroundStyle(.primary).baselineOffset(-2.5)
    }

    private var switches: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: $openAtLogin) {
                Text("Open Leash at login")
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("Limits stay on even when Leash is closed.")
            }
            Divider()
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
            .disabled(notifications == .denied)
            #if DIRECT
                if let checksForUpdates {
                    Divider()
                    AutomaticChecksToggle(isOn: checksForUpdates)
                }
            #endif
        }
    }
}
