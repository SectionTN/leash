import SwiftUI

@main
struct LeashApp: App {
    @State private var control = FilterControl()

    var body: some Scene {
        Window("Leash", id: "main") {
            DebugView(control: control)
                .task {
                    if control.scripted {
                        await control.runArguments(CommandLine.arguments)
                    } else {
                        control.start()
                    }
                }
        }
        .defaultSize(width: 640, height: 720)
        .windowResizability(.contentMinSize)
    }
}
