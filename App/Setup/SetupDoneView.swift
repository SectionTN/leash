import LeashCore
import SwiftUI

/// The last screen: where to find Leash, and open at login, on by default the first time and applied when the user clicks Done.
struct SetupDoneView: View {
    /// The icon the menu bar shows right now, so the user looks for what is really there.
    let glyph: MenuBarGlyph
    let done: (_ openAtLogin: Bool) -> Void
    @State private var openAtLogin: Bool

    init(glyph: MenuBarGlyph, openAtLogin: Bool, done: @escaping (_ openAtLogin: Bool) -> Void) {
        self.glyph = glyph
        self.done = done
        _openAtLogin = State(initialValue: openAtLogin)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Leash is on").font(.title2.bold())
            VStack(alignment: .leading, spacing: 4) {
                Text("Look for \(Image(glyph.rawValue, label: Text("the Leash icon"))) in the menu bar.")
                Text("Click it to see today's data and to allow apps.")
            }
            Toggle(isOn: $openAtLogin) {
                Text("Open Leash at login")
                Text(
                    "Leash keeps limiting data when its app isn't open. Keeping it in the menu bar lets you change things."
                )
            }
            .toggleStyle(.switch)
            HStack {
                Spacer()
                Button("Done") { done(openAtLogin) }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
            }
        }
    }
}
