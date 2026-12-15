import LeashCore
import SwiftUI

/// Step 2: turns the filter on, which shows Apple's prompt. Saving again after Don't Allow shows the prompt again.
struct FilterStep: View {
    let control: FilterControl
    let later: () -> Void
    @State private var asking = false
    @State private var turningOff = false
    @State private var turnOffFailed = false

    var body: some View {
        if control.filterEnabled {
            connection
                .onDisappear { turnOffFailed = false }
        } else {
            permission
        }
    }

    private var connection: some View {
        let extensionActive = control.setup.isActive == true
        let retry = SetupCheck.connection(reachable: control.reachable, extensionActive: extensionActive).action
        return VStack(alignment: .leading, spacing: 10) {
            if !extensionActive || control.reachable == false {
                if extensionActive {
                    Text("The filter is on, but Leash isn't responding. Your last rules may still block connections.")
                }
                Text("If websites stop loading, turn off Leash. Your plans and rules stay saved.")
                    .foregroundStyle(.secondary)
            } else {
                HStack {
                    ProgressView().controlSize(.small)
                    Text("Waiting for the extension…")
                }
            }
            if turnOffFailed {
                Text("Leash couldn't turn off the filter. Try again or turn it off in System Settings.")
                    .foregroundStyle(.red)
            }
            HStack {
                Button(SetupCheck.Action.turnOff.title) {
                    turningOff = true
                    turnOffFailed = false
                    Task {
                        await control.setEnabled(false)
                        turnOffFailed = control.filterEnabled
                        turningOff = false
                    }
                }
                .disabled(turningOff)
                if turningOff { ProgressView().controlSize(.small) }
                Spacer()
                if let retry {
                    Button(retry.title) {
                        asking = true
                        Task {
                            await control.retryConnection()
                            asking = false
                        }
                    }
                    .accessibilityLabel(retry.accessibilityLabel)
                    .disabled(asking || turningOff)
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                }
            }
        }
    }

    private var permission: some View {
        VStack(alignment: .leading, spacing: 10) {
            if control.filterDeclined {
                Text("You clicked Don't Allow").bold()
                Text("Without this, Leash can't count or block. Nothing on your Mac has changed.")
            } else {
                Text("If macOS asks for permission, click Allow.")
                Text(
                    "Leash only counts and blocks on the network with your data plan. Everywhere else it lets everything through."
                )
                .foregroundStyle(.secondary)
            }
            HStack {
                Button("Set Up Later", action: later).keyboardShortcut(.cancelAction)
                Spacer()
                if asking { ProgressView().controlSize(.small) }
                Button(control.filterDeclined ? "Ask Again" : "Continue") {
                    Task {
                        asking = true
                        await control.setEnabled(true)
                        asking = false
                    }
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(asking || control.removingExtension)
            }
        }
    }
}
