import SwiftUI

/// The first screen, shown while nothing is set up.
struct WelcomeView: View {
    let notNow: () -> Void
    let setUp: () -> Void

    var body: some View {
        SetupPage(width: 640, sceneHeight: 330) {
            WelcomeScene()
        } content: {
            VStack(alignment: .leading, spacing: 12) {
                Text("Keep your Mac inside your data plan").sceneTitle(size: 34).accessibilityAddTraits(.isHeader)
                Text(
                    "On the network with your data plan, Leash counts what each app uses and blocks the apps you don't need. On every other network it does nothing."
                )
                .font(.system(size: 15))
                .lineSpacing(4)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    Text("Setup has three steps and takes about a minute.").foregroundStyle(.secondary)
                    Spacer()
                    Button(action: notNow) { Text("Not Now").frame(minHeight: 24) }
                        .keyboardShortcut(.cancelAction)
                        .lightPill()
                    Button(action: setUp) { PillTitle(title: "Set Up Leash", height: 36) }
                        .keyboardShortcut(.defaultAction)
                        .inkPill()
                }
                .controlSize(.large)
                .padding(.top, 10)
            }
            .padding(.horizontal, 34)
            .padding(.vertical, 28)
        }
    }
}
