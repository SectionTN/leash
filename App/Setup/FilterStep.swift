import SwiftUI

/// Step 2: turns the filter on, which shows Apple's prompt. Saving again after Don't Allow shows the prompt again.
struct FilterStep: View {
    let control: FilterControl
    let later: () -> Void
    @State private var asking = false

    var body: some View {
        if control.filterEnabled {
            connection
        } else {
            permission
        }
    }

    private var connection: some View {
        VStack(alignment: .leading, spacing: 10) {
            if control.reachable == false {
                Text("The filter is on, but Leash isn't responding. Your last rules may still block connections.")
                Text("If websites stop loading, turn off Leash. Your plans and rules stay saved.")
                    .foregroundStyle(.secondary)
            } else {
                HStack {
                    ProgressView().controlSize(.small)
                    Text("Waiting for the extension…")
                }
            }
            HStack {
                Button("Turn Off Leash") { Task { await control.setEnabled(false) } }
                Spacer()
                if control.reachable == false {
                    Button("Try Again") {
                        asking = true
                        Task {
                            await control.retryConnection()
                            asking = false
                        }
                    }
                    .disabled(asking)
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
