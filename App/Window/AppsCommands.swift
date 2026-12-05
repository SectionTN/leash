import LeashCore
import SwiftUI

/// The apps selected in the main window's table, with what the Apps menu and the context menu do to them.
@MainActor
struct AppsSelection {
    /// Only apps the user can give a state. What macOS itself needs is left out.
    let apps: Set<AppKey>
    let plan: UUID
    let control: FilterControl
    /// Asks for one daily limit for every selected app.
    let askLimit: () -> Void
    /// Moves the keyboard to the search field.
    let search: () -> Void

    /// One save for every selected app. Nil asks about them again, as if they were new.
    func set(_ state: AppState?) {
        guard !apps.isEmpty else { return }
        Task { await control.setState(state, for: apps, plan: plan) }
    }
}

extension FocusedValues {
    /// Published by the main window while it is in front.
    @Entry var appsSelection: AppsSelection?
}

/// The Apps menu in the menu bar. Its items act on every selected app at once.
struct AppsCommands: Commands {
    @FocusedValue(\.appsSelection) private var selection

    var body: some Commands {
        CommandMenu("Apps") {
            AppsMenuItems(selection: selection, shortcuts: true)
            Divider()
            Button("Search") { selection?.search() }
                .keyboardShortcut("f")
                .disabled(selection == nil)
        }
    }
}

/// Allow, Always Allow, Block, Daily Limit… and Ask Me Again, the same in the Apps menu and the context menu.
struct AppsMenuItems: View {
    let selection: AppsSelection?
    /// The menu bar shows the shortcuts. A context menu doesn't repeat them.
    let shortcuts: Bool

    var body: some View {
        Group {
            item("Allow", "a", [.option, .command]) { selection?.set(.allowed) }
            item("Always Allow", "a", [.option, .shift, .command]) { selection?.set(.essential) }
            item("Block", "b", [.option, .command]) { selection?.set(.blocked) }
            Divider()
            item("Daily Limit…", "l", [.option, .command]) { selection?.askLimit() }
            Divider()
            Button("Ask Me Again") { selection?.set(nil) }
        }
        .disabled(selection?.apps.isEmpty ?? true)
    }

    @ViewBuilder
    private func item(
        _ title: String, _ key: KeyEquivalent, _ modifiers: EventModifiers, action: @escaping () -> Void
    ) -> some View {
        if shortcuts {
            Button(title) { action() }.keyboardShortcut(key, modifiers: modifiers)
        } else {
            Button(title) { action() }
        }
    }
}
