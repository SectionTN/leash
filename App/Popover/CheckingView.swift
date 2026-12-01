import SwiftUI

/// The plan layout as placeholders while Leash loads or checks the network. It waits 300 ms, so a quick answer never flashes it.
struct CheckingView: View {
    /// Checking a network says so, loading says nothing yet.
    let checking: Bool
    let actions: PopoverActions
    @State private var shown = false

    var body: some View {
        PopoverFrame(
            title: checking && shown ? "Checking this network…" : "Leash", subtitle: "", busy: shown, actions: actions
        ) {
            if shown {
                placeholders.redacted(reason: .placeholder).accessibilityHidden(true)
                if checking {
                    Text("Apps keep working while Leash checks. It takes a few seconds.").foregroundStyle(.secondary)
                }
            }
        } leading: {
            EmptyView()
        }
        .task {
            try? await Task.sleep(for: .milliseconds(300))
            shown = true
        }
    }

    private var placeholders: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("400 MB left today").font(.largeTitle.weight(.semibold))
            ProgressView(value: 0.4)
            Text("600 MB of 1 GB used")
            ForEach(0..<4, id: \.self) { _ in
                HStack {
                    Image(systemName: "app.fill").font(.title2)
                    Text("An app name")
                    Spacer()
                    Text("100 MB")
                }
            }
        }
    }
}
