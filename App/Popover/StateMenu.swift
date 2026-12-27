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
    /// The popover's rows show an arrow, with the mark of every state but Allowed beside it.
    var isCompact = false
    /// Leash's own row: the menu says why its state can't change and offers nothing else.
    var fixed = false

    /// The width a compact menu takes. A mark needs more.
    static func compactWidth(marked: Bool) -> CGFloat { marked ? 34 : 24 }

    private var wording: Wording { .current }

    /// Why Leash's own row can't be changed, in its menu and for VoiceOver.
    static let leashNote = "Leash never blocks its own connections"

    var body: some View {
        menu.labelMenu()
    }

    private var menu: some View {
        Menu {
            if fixed {
                Toggle(isOn: .constant(true)) {
                    Text("Always Allowed")
                    Text(Self.leashNote)
                }
                .disabled(true)
            } else {
                choices
            }
        } label: {
            if isCompact {
                arrow
            } else {
                titled
            }
        }
    }

    /// The table names every state, and what isn't plainly allowed stands out.
    private var titled: some View {
        let state = line.rule?.state
        return HStack(spacing: 6) {
            icon
            Text(Self.title(of: state))
                .fontWeight(state == .allowed ? .regular : .semibold)
                .foregroundStyle(state == .allowed ? .secondary : .primary)
            chevron
        }
        .padding(.vertical, 4)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private var arrow: some View {
        HStack(spacing: 2) {
            if line.rule?.state != .allowed { icon }
            chevron
        }
        .padding(.trailing, 7)
        .frame(minWidth: Self.compactWidth(marked: false), minHeight: 24, alignment: .trailing)
        .contentShape(.rect)
    }

    private var chevron: some View {
        Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
    }

    @ViewBuilder
    private var choices: some View {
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
