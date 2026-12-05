import SwiftUI

@main
struct LeashApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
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
        .commands {
            CommandGroup(replacing: .appSettings) { SettingsCommand() }
            CommandGroup(replacing: .appTermination) { QuitCommand(quit: delegate.requestQuit) }
        }
    }
}
