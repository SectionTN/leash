import LeashCore
import SwiftUI

/// An app's state pop-up: Allowed, Always Allowed or Blocked, its daily limit and a top-up, or back to new.
struct StateMenu: View {
    let line: AppLine
    let newApps: NewAppPolicy
    /// Nil removes the app's rule.
    let onChange: (AppState?) -> Void
    let onLimit: () -> Void
    /// Adds today's extra data to the app's own limit. Nil where today's data can't be added.
    var onTopUp: (() -> Void)?
    /// The popover's rows show the state's shape alone.
    var iconOnly = false

    private var wording: Wording { .current }

    var body: some View {
        Menu {
            Toggle("Allowed", isOn: choosing(.allowed))
            Toggle(isOn: choosing(.essential)) {
                Text("Always Allowed")
                Text("Keeps working when today's data runs out")
            }
            Toggle("Blocked", isOn: choosing(.blocked))
            Divider()
            Button(line.rule?.dailyLimit.map { "Daily Limit: \(wording.bytes($0))…" } ?? "Daily Limit…") {
                onLimit()
            }
            .accessibilityLabel(
                line.rule?.dailyLimit.map { "Daily limit, \(wording.forVoiceOver.bytes($0))" } ?? "Daily limit")
            // An app's top-up raises only its own limit, so it is offered once the app has one.
            if line.rule?.dailyLimit != nil, let onTopUp {
                Button("\(AddDataAmount.title) Today") { onTopUp() }
                    .accessibilityLabel("\(AddDataAmount.accessibilityTitle) today")
            }
            Divider()
            Button(newApps.resetRuleTitle) { onChange(nil) }
        } label: {
            if iconOnly {
                icon
            } else {
                Label {
                    Text(Self.title(of: line.rule?.state))
                } icon: {
                    icon
                }
            }
        }
        .fixedSize()
    }

    private var icon: some View {
        Image(systemName: Self.symbol(of: line.rule?.state)).foregroundStyle(Self.tint(of: line.rule?.state))
    }

    static func title(of state: AppState?) -> String {
        switch state {
        case .some(let state): state.title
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
        Binding(get: { line.rule?.state == state }, set: { if $0 { onChange(state) } })
    }
}
