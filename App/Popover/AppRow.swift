import LeashCore
import SwiftUI

/// One app: its icon and name, why it is cut or what kind of app it is, today's bytes, and its state pop-up.
struct AppRow: View {
    let line: AppLine
    /// Today's allowance is used up, so Essential apps say they still work.
    let over: Bool
    let planName: String
    let control: FilterControl
    @State private var editingLimit = false

    private var wording: Wording { .current }

    var body: some View {
        let presentation = AppPresentation.of(line.app)
        HStack(spacing: 10) {
            Image(nsImage: presentation.icon).resizable().frame(width: 24, height: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(presentation.name).lineLimit(1)
                if let note = line.note(over: over, wording: wording) {
                    Text(note).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            Text(wording.bytes(line.today)).monospacedDigit().foregroundStyle(.secondary)
            StateMenu(
                line: line, onChange: { state in Task { await control.setState(state, for: line.app) } },
                onLimit: { editingLimit = true },
                onTopUp: { Task { await control.addTopUp(for: line.app) } })
        }
        .popover(isPresented: $editingLimit, arrowEdge: .trailing) {
            LimitEditor(appName: presentation.name, planName: planName, limit: line.rule?.dailyLimit) { limit in
                editingLimit = false
                Task { await control.setLimit(limit, for: line.app) }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(line.accessibilityLabel(name: presentation.name, over: over, wording: wording))
        .accessibilityActions {
            Button("Allow") { set(.allowed) }
            Button("Always Allow") { set(.essential) }
            Button("Block") { set(.blocked) }
            Button("Set Daily Limit") { editingLimit = true }
        }
    }

    private func set(_ state: AppState) {
        Task { await control.setState(state, for: line.app) }
    }
}
