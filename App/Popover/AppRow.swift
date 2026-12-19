import LeashCore
import SwiftUI

/// One app: its icon and name, today's bytes, its state as an icon pop-up, and why it is cut.
struct AppRow: View {
    let line: AppLine
    /// Today's allowance is used up, so Essential apps say they still work.
    let over: Bool
    /// False when a notice or the used-up box above already says why the app stopped.
    var showsStatus = true
    let planName: String
    let control: FilterControl
    let focus: FocusState<AppKey?>.Binding
    @State private var editingLimit = false

    private var wording: Wording { .current }
    private static let iconSize: CGFloat = 24

    var body: some View {
        let presentation = AppPresentation.of(line.app)
        let newApps = control.policy(for: control.currentPlanID)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(nsImage: presentation.icon).resizable().frame(width: Self.iconSize, height: Self.iconSize)
                Text(presentation.name).lineLimit(1)
                Spacer(minLength: 8)
                Text(wording.bytes(line.today)).monospacedDigit().foregroundStyle(.secondary)
                StateMenu(
                    line: line, newApps: newApps, onChange: set,
                    onLimit: { editingLimit = true }, onTopUp: addTopUp, iconOnly: true
                )
                .help(StateMenu.title(of: line.rule?.state))
                .focused(focus, equals: line.app)
            }
            // The status runs under the figure and the menu too, so a reason is read whole.
            if showsStatus, let status = line.status(over: over, wording: wording) {
                Text(status).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, Self.iconSize + 10)
            }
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
            if line.rule?.dailyLimit != nil {
                Button("\(wording.forVoiceOver.addData(AddDataAmount.current)) Today", action: addTopUp)
            }
            Button(newApps.resetRuleTitle) { set(nil) }
        }
    }

    private func set(_ state: AppState?) {
        Task { await control.setState(state, for: line.app) }
    }

    private func addTopUp() {
        Task { await control.addTopUp(for: line.app) }
    }
}
