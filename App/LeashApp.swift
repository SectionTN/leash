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
            MainView(control: delegate.control)
        }
        .defaultSize(width: 960, height: 660)
        .windowResizability(.contentMinSize)
        .defaultLaunchBehavior(.suppressed)

        #if DEBUG
            Window("Developer", id: WindowID.developer.rawValue) {
                DebugView(control: delegate.control)
            }
            .defaultSize(width: 640, height: 720)
            .windowResizability(.contentMinSize)
            .defaultLaunchBehavior(.suppressed)
        #endif

        Settings {
            SettingsView(control: delegate.control)
        }
        .commands {
            CommandGroup(replacing: .appSettings) { SettingsCommand() }
            CommandGroup(replacing: .appTermination) { QuitCommand(quit: delegate.requestQuit) }
            AppsCommands()
            #if DEBUG
                CommandGroup(after: .windowArrangement) { DeveloperWindowCommand() }
            #endif
        }
    }
}
