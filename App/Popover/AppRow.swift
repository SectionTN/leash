import LeashCore
import SwiftUI

/// One app: its icon and name, today's bytes, its state menu, and why it is cut.
struct AppRow: View {
    static let height: CGFloat = 38
    /// How far a menu reaches past the row, which puts its arrow near the edge.
    static let menuOverhang: CGFloat = 4

    let line: AppLine
    /// Today's allowance is used up, so Essential apps say they still work.
    let over: Bool
    /// False when a notice or the card above already says why the app stopped.
    var showsStatus = true
    /// Room for the menus of the whole list, so the figures stand in one column.
    let menuWidth: CGFloat
    let planName: String
    let control: FilterControl
    let focus: FocusState<AppKey?>.Binding
    @State private var editingLimit = false

    private var wording: Wording { .current }

    var body: some View {
        let presentation = AppPresentation.of(line.app)
        let newApps = control.policy(for: control.currentPlanID)
        let fixed = line.app == control.leash
        let status = showsStatus ? line.status(over: over, wording: wording) : nil
        HStack(spacing: 10) {
            Image(nsImage: presentation.icon).resizable().frame(width: 24, height: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(presentation.name).fontWeight(.medium).lineLimit(1)
                if let status, line.today > 0 {
                    Text(status).font(.subheadline).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            // An app with no data today says when it tried in place of a zero.
            if let status, line.today == 0 {
                Text(status).font(.callout).foregroundStyle(.secondary).monospacedDigit()
            } else {
                RowFigure(bytes: line.today)
            }
            StateMenu(
                line: line, newApps: newApps, onChange: set,
                onLimit: { editingLimit = true }, onTopUp: addTopUp, isCompact: true, fixed: fixed
            )
            .frame(width: menuWidth, alignment: .trailing)
            .padding(.trailing, -Self.menuOverhang)
            .help(StateMenu.title(of: line.rule?.state))
            .focused(focus, equals: line.app)
        }
        .padding(.vertical, 4)
        .frame(minHeight: Self.height)
        .popover(isPresented: $editingLimit, arrowEdge: .trailing) {
            LimitEditor(
                appName: presentation.name, icon: presentation.icon, planName: planName, limit: line.rule?.dailyLimit
            ) { limit in
                editingLimit = false
                Task { await control.setLimit(limit, for: line.app) }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(line.accessibilityLabel(name: presentation.name, over: over, wording: wording))
        .accessibilityHint(fixed ? "\(StateMenu.leashNote)." : "")
        .accessibilityActions {
            if !fixed {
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
    }

    private func set(_ state: AppState?) {
        Task { await control.setState(state, for: line.app) }
    }

    private func addTopUp() {
        Task { await control.addTopUp(for: line.app) }
    }
}
