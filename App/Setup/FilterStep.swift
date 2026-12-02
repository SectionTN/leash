import SwiftUI

/// Step 2: turns the filter on, which shows Apple's prompt. Saving again after Don't Allow shows the prompt again.
struct FilterStep: View {
    let control: FilterControl
    let later: () -> Void
    @State private var asking = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if control.filterDeclined {
                Text("You clicked Don't Allow").bold()
                Text("Without this, Leash can't count or block. Nothing on your Mac has changed.")
            } else {
                Text("macOS asks once. Click Allow.")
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
                .disabled(asking)
            }
        }
    }
}
