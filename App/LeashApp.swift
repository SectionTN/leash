import SwiftUI

@main
struct LeashApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    private var mainSize: CGSize {
        #if DEBUG
            if let size = Demo.windowSize { return size }
            if Demo.isOn, CommandLine.arguments.contains("-LeashDemoLarge") {
                return CGSize(width: 1280, height: 800)
            }
            if Demo.isOn, CommandLine.arguments.contains("-LeashDemoSmall") {
                return CGSize(width: 760, height: 520)
            }
        #endif
        return CGSize(width: 960, height: 660)
    }

    var body: some Scene {
        Window("Set Up Leash", id: WindowID.setup.rawValue) {
            SetupView(control: delegate.control, notifier: delegate.notifier)
        }
        .windowResizability(.contentSize)
        .defaultLaunchBehavior(.suppressed)

        Window("Leash", id: WindowID.main.rawValue) {
            MainView(control: delegate.control)
        }
        .defaultSize(width: mainSize.width, height: mainSize.height)
        .windowResizability(.contentMinSize)
        .defaultLaunchBehavior(.suppressed)

        Settings {
            SettingsView(control: delegate.control, notifier: delegate.notifier)
        }
        .commands {
            CommandGroup(replacing: .appSettings) { SettingsCommand() }
            #if DIRECT
                CommandGroup(after: .appInfo) { CheckForUpdatesButton() }
            #endif
            CommandGroup(replacing: .appTermination) { QuitCommand(quit: delegate.requestQuit) }
            AppsCommands()
        }
    }
}
