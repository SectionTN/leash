import LeashCore
import SwiftUI

/// Review today's traffic before switching a plan or the default back to blocking.
struct PolicyReview: View {
    let control: FilterControl
    let plans: [Plan]
    let confirm: ([UUID: Set<AppKey>]) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var entries: [UUID: [AppUsage]] = [:]
    @State private var selections: [UUID: Set<AppKey>] = [:]
    @State private var loaded: PolicyReviewRequest?

    private var request: PolicyReviewRequest {
        PolicyReviewRequest(
            plans: plans, snapshot: control.reachable == true ? control.snapshot : nil,
            now: control.now, calendar: .leash)
    }

    var body: some View {
        let query = request
        VStack(alignment: .leading, spacing: 14) {
            Text("Keep any apps allowed?").font(.title2.bold())
            Text(
                "These apps used data today without a rule. Select the ones that can keep using data. Leash will block the rest."
            )
            .fixedSize(horizontal: false, vertical: true)
            if loaded == query {
                List {
                    ForEach(plans) { plan in
                        Section(plan.name) {
                            if let apps = entries[plan.id] {
                                if apps.isEmpty { Text("No new apps used data today.").foregroundStyle(.secondary) }
                                ForEach(apps, id: \.app) { entry in
                                    row(entry, plan: plan.id)
                                }
                            } else {
                                Text("Today's usage is unavailable. New apps on this plan will be blocked.")
                                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
                .listStyle(.inset)
            } else {
                ProgressView(query.waiting ? "Saving the last few seconds of usage…" : "Checking today's apps…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            HStack {
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button("Block New Apps") {
                    guard loaded == request, query.day == CalendarDay(Date(), calendar: .leash) else { return }
                    dismiss()
                    confirm(selections)
                }
                .keyboardShortcut(.defaultAction)
                .disabled(loaded != query)
            }
        }
        .padding(20)
        .frame(width: 440, height: 410)
        .task(id: query) {
            guard !query.waiting else { return }
            let date = control.now
            if loaded?.day != query.day { selections = [:] }
            var found: [UUID: [AppUsage]] = [:]
            for plan in plans {
                guard let source = query.sources[plan.id] else { continue }
                found[plan.id] = await control.unruledUsageToday(for: plan, on: date, source: source)
                if Task.isCancelled { return }
            }
            guard query == request else { return }
            for id in selections.keys {
                selections[id]?.formIntersection(found[id]?.map(\.app) ?? [])
            }
            entries = found
            loaded = query
        }
    }

    private func row(_ entry: AppUsage, plan: UUID) -> some View {
        let app = AppPresentation.of(entry.app)
        return Toggle(
            isOn: Binding(
                get: { selections[plan]?.contains(entry.app) == true },
                set: { keep in
                    if keep {
                        selections[plan, default: []].insert(entry.app)
                    } else {
                        selections[plan]?.remove(entry.app)
                    }
                }
            )
        ) {
            HStack {
                Image(nsImage: app.icon).resizable().frame(width: 22, height: 22).accessibilityHidden(true)
                Text(app.name).lineLimit(1)
                Spacer()
                Text(Wording.current.bytes(entry.totals.total)).monospacedDigit().foregroundStyle(.secondary)
            }
        }
        .accessibilityLabel("Keep \(app.name) allowed, \(Wording.current.spoken(entry.totals.total)) today")
    }
}
