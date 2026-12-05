import LeashCore
import SwiftUI

/// A network that isn't a plan, the normal state at home: no warning colour, Mark as Plan…, and the plans Leash knows.
struct NotPlanView: View {
    let network: NetworkID
    let control: FilterControl
    let actions: PopoverActions
    @State private var marking = false

    private var wording: Wording { .current }

    var body: some View {
        PopoverFrame(title: "\(network.interfaceType.displayName) network", subtitle: "Not a plan", actions: actions) {
            if marking {
                MarkPlanView(control: control, network: network, cancelTitle: "Cancel") { marking = false }
            } else {
                ContentUnavailableView {
                    Label {
                        Text("This network isn't a plan")
                    } icon: {
                        GlyphIcon(glyph: .idle)
                    }
                } description: {
                    Text("Leash is doing nothing here. If this network has a data limit, mark it as a plan.")
                } actions: {
                    Button("Mark as Plan…") { marking = true }
                }
                if !control.configuration.plans.isEmpty { plans }
            }
        } leading: {
            EmptyView()
        }
    }

    private var plans: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Your plans")
                .font(.caption.weight(.semibold))
                .textCase(.uppercase)
                .foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)
            ForEach(control.configuration.plans) { plan in
                HStack {
                    Text(plan.name)
                    Spacer()
                    Text(wording.planLine(plan, on: control.now)).foregroundStyle(.secondary).monospacedDigit()
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}
