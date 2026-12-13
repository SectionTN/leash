import LeashCore
import SwiftUI

/// A network that isn't a plan, the normal state at home: no warning colour, Mark as Plan…, and the plans Leash knows.
struct NotPlanView: View {
    let network: NetworkID
    let control: FilterControl
    let actions: PopoverActions
    let marked: (UUID) -> Void
    @State private var marking = false
    @State private var draft = PlanDraft()

    private var wording: Wording { .current }

    var body: some View {
        PopoverFrame(title: network.interfaceType.networkTitle, subtitle: "No data plan", actions: actions) {
            if marking {
                MarkPlanView(control: control, network: network, draft: $draft, cancelTitle: "Cancel", marked: marked) {
                    marking = false
                }
            } else {
                ContentUnavailableView {
                    Label {
                        Text("No data plan on this network")
                    } icon: {
                        GlyphIcon(glyph: .idle)
                    }
                } description: {
                    Text("Leash isn't counting or blocking here. If this network has a data limit, add its data plan.")
                } actions: {
                    Button("Add Data Plan…") {
                        draft = PlanDraft()
                        marking = true
                    }
                }
                if !control.configuration.plans.isEmpty { plans }
            }
        } leading: {
            EmptyView()
        }
    }

    private var plans: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Your data plans")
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
