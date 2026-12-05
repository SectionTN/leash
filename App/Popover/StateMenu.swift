import LeashCore
import SwiftUI

/// An app's state pop-up: Allowed, Essential or Blocked, its daily limit and a top-up, or back to new. Each applies at once.
struct StateMenu: View {
    let line: AppLine
    let control: FilterControl
    @Binding var editingLimit: Bool

    private var wording: Wording { .current }

    var body: some View {
        Menu {
            Toggle("Allowed", isOn: choosing(.allowed))
            Toggle(isOn: choosing(.essential)) {
                Text("Essential")
                Text("Skips the day's allowance")
            }
            Toggle("Blocked", isOn: choosing(.blocked))
            Divider()
            Button(line.rule?.dailyLimit.map { "Daily Limit: \(wording.bytes($0))…" } ?? "Daily Limit…") {
                editingLimit = true
            }
            // An app's top-up raises only its own limit, so it is offered once the app has one.
            if line.rule?.dailyLimit != nil {
                Button("Add 200 MB Today") { Task { await control.addTopUp(for: line.app) } }
            }
            Divider()
            Button("Reset to New") { set(nil) }
        } label: {
            Label {
                Text(Self.title(of: line.rule?.state))
            } icon: {
                Image(systemName: Self.symbol(of: line.rule?.state)).foregroundStyle(Self.tint(of: line.rule?.state))
            }
        }
        .fixedSize()
    }

    static func title(of state: AppState?) -> String {
        switch state {
        case .allowed: "Allowed"
        case .essential: "Essential"
        case .blocked: "Blocked"
        case nil: "New"
        }
    }

    /// Each state has its own shape, so colour is never the only sign.
    static func symbol(of state: AppState?) -> String {
        switch state {
        case .allowed: "checkmark.circle"
        case .essential: "shield"
        case .blocked: "nosign"
        case nil: "questionmark.circle"
        }
    }

    static func tint(of state: AppState?) -> Color {
        switch state {
        case .allowed: .green
        case .essential: .accentColor
        case .blocked: .red
        case nil: .orange
        }
    }

    /// A checkmark item: ticked for the current state, and choosing it again changes nothing.
    private func choosing(_ state: AppState) -> Binding<Bool> {
        Binding(get: { line.rule?.state == state }, set: { if $0 { set(state) } })
    }

    private func set(_ state: AppState?) {
        Task { await control.setState(state, for: line.app) }
    }
}
