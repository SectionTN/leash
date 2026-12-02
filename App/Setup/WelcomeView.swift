import SwiftUI

/// The first screen, shown while nothing is set up.
struct WelcomeView: View {
    let notNow: () -> Void
    let setUp: () -> Void

    private let points = [
        "It counts everything, so its numbers match your carrier's.",
        "New apps stay blocked until you allow them.",
        "It counts how much each app uses. It doesn't record sites or what you do.",
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 64, height: 64)
                .accessibilityHidden(true)
            Text("Keep your Mac inside your data plan").font(.title2.bold())
            Text(
                "On the network with your data plan, Leash counts what each app uses and blocks the apps you don't need. On every other network it does nothing."
            )
            VStack(alignment: .leading, spacing: 8) {
                ForEach(points, id: \.self) { point in
                    Label {
                        Text(point)
                    } icon: {
                        Image(systemName: "checkmark").foregroundStyle(.green)
                    }
                }
            }
            Text("Setup has three steps and takes about a minute.").foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Not Now", action: notNow).keyboardShortcut(.cancelAction)
                Button("Set Up Leash", action: setUp).keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}
