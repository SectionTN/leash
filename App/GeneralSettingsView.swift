import LeashCore
import ServiceManagement
import SwiftUI

/// Open at login, the menu bar text, the Add Data amount and what Quit does with the filter.
struct GeneralSettingsView: View {
    let control: FilterControl
    @AppStorage(QuitChoice.key) private var quitChoice = QuitChoice.ask
    @State private var review = false
    @State private var privacy = false
    @State private var openAtLogin = false

    var body: some View {
        Form {
            Section {
                Toggle(isOn: Binding(get: { openAtLogin }, set: { setOpenAtLogin($0) })) {
                    Text("Open Leash at login")
                    Text("Limits stay on even when Leash is closed.")
                }
                Picker(
                    "Show in menu bar",
                    selection: Binding(get: { MenuBarText.current }, set: { MenuBarText.current = $0 })
                ) {
                    ForEach(MenuBarText.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            }
            Section {
                Picker(
                    "Add Data amount",
                    selection: Binding(get: { AddDataAmount.current }, set: { AddDataAmount.current = $0 })
                ) {
                    ForEach(AddDataAmount.choices, id: \.self) { amount in
                        Text(Wording.current.bytes(amount))
                            .accessibilityLabel(Wording.current.forVoiceOver.bytes(amount))
                            .tag(amount)
                    }
                }
                .accessibilityValue(Wording.current.forVoiceOver.bytes(AddDataAmount.current))
                Picker(
                    "New apps on a data plan",
                    selection: Binding(
                        get: { control.newAppPolicy },
                        set: { policy in
                            if policy == .block, control.newAppPolicy != .block, !affectedPlans.isEmpty {
                                review = true
                            } else {
                                Task { await control.setNewApps(policy) }
                            }
                        })
                ) {
                    ForEach(NewAppPolicy.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .disabled(control.snapshot?.followsNewAppPolicy == false)
                if let note = newAppsNote {
                    Text(note)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Picker("When I quit Leash", selection: $quitChoice) {
                    ForEach(QuitChoice.allCases) { Text($0.title).tag($0) }
                }
            }
            Section {
                Text(Wording.current.unitsNote)
                    .foregroundStyle(.secondary)
                Button("Privacy Policy…") { privacy = true }
                    .buttonStyle(.link)
                    .sheet(isPresented: $privacy) { PrivacyPolicyView() }
            }
        }
        .formStyle(.grouped)
        .sheet(isPresented: $review) {
            PolicyReview(control: control, plans: affectedPlans) { choices in
                Task { await control.setNewApps(.block, allowing: choices) }
            }
        }
        .onAppear {
            #if DEBUG
                if Demo.isOn { return }
            #endif
            openAtLogin = SMAppService.mainApp.status == .enabled
        }
        .scrollDisabled(true)
        .fixedSize(horizontal: false, vertical: true)
    }

    /// How to fix the New apps choice when the filter can't follow it, or what Allow and Count does.
    private var newAppsNote: String? {
        control.snapshot?.followsNewAppPolicy == false
            ? "Reinstall Leash in Settings > Setup to use this." : control.newAppPolicy.caption
    }

    private var affectedPlans: [Plan] {
        control.configuration.plans.filter { $0.newApps == nil || control.snapshot?.followsPlanPolicy == false }
    }

    /// The switch shows what macOS reports after the change, so a refused change flips it back.
    private func setOpenAtLogin(_ on: Bool) {
        #if DEBUG
            if Demo.isOn {
                openAtLogin = on
                return
            }
        #endif
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            FileHandle.standardError.write(Data("leash: open at login wasn't changed: \(error)\n".utf8))
        }
        openAtLogin = SMAppService.mainApp.status == .enabled
    }
}
