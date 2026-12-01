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
                Text("Without the filter, Leash can't count or block. Nothing on your Mac has changed.")
            } else {
                Text("macOS asks once. Click Allow.")
                Text(
                    "The filter only counts and blocks on networks you mark as a plan. Everywhere else it lets everything through."
                )
                .foregroundStyle(.secondary)
            }
            HStack {
                Button("Set Up Later", action: later).keyboardShortcut(.cancelAction)
                Spacer()
                if asking { ProgressView().controlSize(.small) }
                Button(control.filterDeclined ? "Ask Again" : "Turn On Filter") {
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
