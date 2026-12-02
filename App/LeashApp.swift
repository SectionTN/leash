import SwiftUI

@main
struct LeashApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        MenuBarExtra(isInserted: .constant(!delegate.control.scripted)) {
            PopoverView(control: delegate.control)
        } label: {
            MenuBarLabel(control: delegate.control)
        }
        .menuBarExtraStyle(.window)

        Window("Set Up Leash", id: WindowID.setup.rawValue) {
            SetupView(control: delegate.control)
        }
        .windowResizability(.contentSize)
        .defaultLaunchBehavior(.suppressed)

        Window("Leash", id: WindowID.main.rawValue) {
            DebugView(control: delegate.control)
        }
        .defaultSize(width: 640, height: 720)
        .windowResizability(.contentMinSize)
        .defaultLaunchBehavior(.suppressed)

        Settings {
            SettingsView()
        }
        .commands { CommandGroup(replacing: .appSettings) { SettingsCommand() } }
    }
}
