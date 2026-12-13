import LeashCore
import SwiftUI

/// The window's sidebar: every data plan with the one the Mac is on marked, and the way to add one for this network.
struct PlanSidebar: View {
    let control: FilterControl
    let selection: SidebarItem?
    let offer: AddPlanOffer
    let select: (SidebarItem?) -> Void
    let add: () -> Void

    private var wording: Wording { .current }

    var body: some View {
        List(selection: Binding(get: { selection }, set: { select($0) })) {
            Section("Data Plans") {
                ForEach(control.configuration.plans) { plan in
                    row(plan).tag(SidebarItem.plan(plan.id))
                }
            }
            if !control.configuration.plans.isEmpty {
                Section("More") {
                    Label("History", systemImage: "chart.bar").tag(SidebarItem.history)
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { addPlan }
    }

    private func row(_ plan: Plan) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(plan.name).fontWeight(.medium).lineLimit(1)
            Group {
                if control.currentPlanID == plan.id {
                    HStack(spacing: 5) {
                        Circle().fill(.green).frame(width: 7, height: 7).accessibilityHidden(true)
                        Text("On this network")
                    }
                } else {
                    Text(wording.planLine(plan, on: control.now)).monospacedDigit()
                }
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    /// The reason sits outside the button, so it stays readable while the button is dimmed.
    private var addPlan: some View {
        VStack(alignment: .leading, spacing: 1) {
            Button {
                add()
            } label: {
                Label("Add Data Plan…", systemImage: "plus")
            }
            .buttonStyle(.borderless)
            .disabled(!offer.isOffered)
            .accessibilityHint(offer.reason ?? "")
            if let reason = offer.reason {
                Text(reason).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
}
