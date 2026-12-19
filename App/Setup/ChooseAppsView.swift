import LeashCore
import SwiftUI

struct ChooseAppsView: View {
    let control: FilterControl
    let planID: UUID
    let planName: String
    @Binding var chosen: Set<AppKey>
    let done: () -> Void
    @State private var apps: [OpenApp] = []
    @State private var selected: AppKey?
    @State private var saving = false
    @State private var saveFailed = false
    @FocusState private var listFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Choose what can use data").sceneTitle(size: 28).accessibilityAddTraits(.isHeader)
                Text(Wording.current.chooseAppsBody(planName: planName))
                    .font(.system(size: 14))
                    .lineSpacing(2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if apps.isEmpty {
                ProgressView().frame(maxWidth: .infinity, minHeight: 70)
            } else {
                List(apps, id: \.key, selection: $selected) { app in
                    Toggle(isOn: choice(for: app.key)) {
                        HStack {
                            Image(nsImage: AppPresentation.of(app.key).icon)
                                .resizable().frame(width: 22, height: 22).accessibilityHidden(true)
                            Text(app.name).lineLimit(1)
                        }
                        .frame(minHeight: 32)
                    }
                    .toggleStyle(.switch)
                    .accessibilityLabel(app.name)
                    .tag(app.key)
                }
                .listStyle(.inset)
                .scrollContentBackground(.hidden)
                // On a small screen the popover gives it less, and it scrolls.
                .frame(minHeight: min(100, listHeight), idealHeight: listHeight, maxHeight: listHeight)
                .focused($listFocused)
                .onAppear { listFocused = true }
                .onKeyPress(.space, phases: .down) { _ in
                    guard let selected else { return .ignored }
                    choice(for: selected).wrappedValue.toggle()
                    return .handled
                }
                .modifier(Boxed(horizontal: 0, vertical: 0))
            }
            if saveFailed {
                Text("Leash couldn't save your choices. Try again or skip this step.")
                    .foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 8) {
                Spacer()
                Button("Skip", action: done).keyboardShortcut(.cancelAction)
                Button(Wording.current.allowApps(chosen.count), action: allow)
                    .keyboardShortcut(.defaultAction)
                    .inkPill()
                    .disabled(apps.isEmpty || chosen.isEmpty)
            }
            .lightPill()
            .controlSize(.large)
        }
        .disabled(saving)
        .task {
            let open = await RunningApps.open()
            guard !Task.isCancelled else { return }
            apps = OpenApps.candidates(
                open, rules: control.configuration.rules[planID] ?? [:], excluding: [], leash: control.leash)
            chosen.formIntersection(apps.map(\.key))
            if apps.isEmpty { done() } else { selected = apps.first?.key }
        }
    }

    private var listHeight: CGFloat { min(260, CGFloat(apps.count) * 40 + 20) }

    private func choice(for key: AppKey) -> Binding<Bool> {
        Binding {
            chosen.contains(key)
        } set: { on in
            selected = key
            if on { chosen.insert(key) } else { chosen.remove(key) }
        }
    }

    private func allow() {
        guard !saving, !apps.isEmpty, !chosen.isEmpty else { return }
        saving = true
        Task {
            defer { saving = false }
            let keys = control.configuration.newlyChosen(chosen, plan: planID, leash: control.leash)
            guard !keys.isEmpty else { return done() }
            await control.setState(.allowed, for: keys, plan: planID)
            saveFailed = !control.configuration.newlyChosen(keys, plan: planID, leash: control.leash).isEmpty
            if !saveFailed { done() }
        }
    }
}
