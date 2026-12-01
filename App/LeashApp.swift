import SwiftUI

@main
struct LeashApp: App {
    @State private var control = FilterControl()

    var body: some Scene {
        Window("Leash", id: "main") {
            ControlView(control: control)
                .task { await control.runArguments(CommandLine.arguments) }
        }
        .windowResizability(.contentSize)
    }
}

struct ControlView: View {
    let control: FilterControl

    var body: some View {
        Form {
            HStack {
                Button("Activate") { Task { await control.activate() } }
                Button("Enable") { Task { await control.setEnabled(true) } }
                Button("Disable") { Task { await control.setEnabled(false) } }
                Button("Ping") { Task { await control.ping() } }
            }
            Text(control.status).font(.callout.monospaced()).textSelection(.enabled)
        }
        .padding()
        .frame(width: 520)
    }
}
