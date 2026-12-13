import SwiftUI

@main
struct LeashApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        Window("Set Up Leash", id: WindowID.setup.rawValue) {
            SetupView(control: delegate.control, notifier: delegate.notifier)
        }
        .windowResizability(.contentSize)
        .defaultLaunchBehavior(.suppressed)

        Window("Leash", id: WindowID.main.rawValue) {
            MainView(control: delegate.control)
        }
        .defaultSize(width: 960, height: 660)
        .windowResizability(.contentMinSize)
        .defaultLaunchBehavior(.suppressed)

        Settings {
            SettingsView(control: delegate.control, notifier: delegate.notifier)
        }
        .commands {
            CommandGroup(replacing: .appSettings) { SettingsCommand() }
            CommandGroup(replacing: .appTermination) { QuitCommand(quit: delegate.requestQuit) }
            AppsCommands()
        }
    }
}
