import LeashCore
import SwiftUI
import UserNotifications

struct NotificationsSettingsView: View {
    let notifier: Notifier

    var body: some View {
        Form {
            Section {
                if notifier.authorization == .denied {
                    Text("Notifications for Leash are off in System Settings.")
                        .foregroundStyle(.secondary)
                }
                ForEach(MomentKind.allCases, id: \.self) { kind in
                    Toggle(isOn: binding(for: kind)) {
                        Text(kind.settingTitle)
                        if let note = kind.settingNote { Text(note) }
                    }
                    .toggleStyle(.switch)
                    .disabled(notifier.authorization == .denied || notifier.asking)
                }
            } header: {
                Text("Tell me when")
            } footer: {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Sound only when today's data is used up.")
                    Button("Notification Settings…") { openSettings() }
                }
            }
        }
        .formStyle(.grouped)
        .fixedSize(horizontal: false, vertical: true)
        .task { await notifier.refreshAuthorization() }
    }

    private func binding(for kind: MomentKind) -> Binding<Bool> {
        Binding {
            notifier.authorized && notifier.switches.isOn(kind)
        } set: { on in
            if notifier.authorized {
                notifier.switches.set(kind, on: on)
            } else if on && notifier.authorization == .notDetermined {
                Task {
                    if await notifier.requestPermission() { notifier.switches.set(kind, on: true) }
                }
            }
        }
    }

    private func openSettings() {
        #if DEBUG
            if Demo.isOn { return }
        #endif
        let pane = "x-apple.systempreferences:com.apple.Notifications-Settings.extension"
        if let page = URL(string: "\(pane)?id=\(LeashIDs.appBundleID)"), NSWorkspace.shared.open(page) { return }
        if let url = URL(string: pane) { NSWorkspace.shared.open(url) }
    }
}
