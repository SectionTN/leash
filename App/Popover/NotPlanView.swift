import LeashCore
import SwiftUI

/// A network that isn't a plan, the normal state at home: no warning colour, Add Data Plan…, and the plans Leash knows.
struct NotPlanView: View {
    let network: NetworkID
    let control: FilterControl
    let actions: PopoverActions
    let marked: (UUID) -> Void
    /// Add Data Plan… opens the form.
    @State private var showsForm = false
    @State private var marking = PlanMarking.editing
    @State private var draft = PlanDraft()

    private var wording: Wording { .current }

    var body: some View {
        PopoverScroll(drawsEdge: showsForm) {
            if showsForm {
                SceneStrip(control: control, actions: actions)
                PopoverWarnings(control: control)
                MarkPlanFields(control: control, network: network, draft: $draft, marking: marking)
                    .buttonBorderShape(.capsule)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 16)
                    .padding(.horizontal, PopoverView.inset)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    StatusCard(
                        title: "No data plan on this network", message: "Leash isn't counting or blocking here.",
                        control: control, actions: actions
                    ) {
                        Button {
                            draft = PlanDraft()
                            marking = .editing
                            showsForm = true
                        } label: {
                            PillTitle(title: "Add Data Plan…", height: 30)
                        }
                        .inkPill()
                    }
                    if !control.configuration.plans.isEmpty { plans }
                }
                .padding(.bottom, 16)
            }
        } footer: {
            if showsForm {
                MarkPlanButtons(
                    control: control, network: network, draft: draft, marking: $marking, cancelTitle: "Cancel",
                    marked: marked
                ) {
                    showsForm = false
                }
                .buttonBorderShape(.capsule)
                .padding(.horizontal, PopoverView.inset)
                .padding(.top, 10)
                .padding(.bottom, 16)
            }
            OpenLeashFooter(actions: actions) {}
        }
    }

    private var plans: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Your data plans")
                .font(.callout.weight(.semibold))
                .foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(control.configuration.plans) { plan in
                    if plan.id != control.configuration.plans.first?.id { Divider() }
                    HStack {
                        Text(plan.name).fontWeight(.medium)
                        Spacer(minLength: 8)
                        Text(wording.planLine(plan, on: control.now))
                            .font(.callout).foregroundStyle(.secondary).monospacedDigit()
                    }
                    .frame(minHeight: 38)
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .padding(.top, 14)
        .padding(.horizontal, PopoverView.inset)
    }
}
