import AppKit
import LeashCore
import SwiftUI

/// The Setup tab: the same checks as setup, read live, each with its fix, then the way to remove Leash.
struct SetupSettingsView: View {
    let control: FilterControl
    @Environment(\.openWindow) private var openWindow
    /// The actions under way, so their rows show progress and a second click starts nothing.
    @State private var running: Set<SetupCheck.Action> = []
    @State private var removing = false
    @State private var copying = false
    @State private var confirmingRemoval = false
    @State private var removalFailure: ExtensionSetup.RemovalFailure?

    private var checks: [SetupCheck] {
        let active = control.setup.isActive
        return [
            .installation(control.setup.phase, version: control.setup.version, update: control.setup.update),
            control.filterCheck,
            .counting(control.snapshot, reachable: control.reachable),
            .connection(reachable: control.reachable, extensionActive: active),
        ]
    }

    /// macOS takes one extension request at a time, so an install and a removal never overlap, wherever they started.
    private var extensionRequestRunning: Bool {
        removing || control.setup.isChanging || !running.isDisjoint(with: [.install, .reinstall, .installAgain])
    }

    private func disabled(_ action: SetupCheck.Action) -> Bool {
        switch action {
        case .openSystemSettings, .showInFinder: false
        case .install, .reinstall, .installAgain, .retryExtensionCheck, .retryConnection:
            extensionRequestRunning || !running.isDisjoint(with: [.retryExtensionCheck, .retryConnection])
        case .turnOn, .retryCounting: running.contains(action) || control.removingExtension
        case .turnOff: running.contains(action)
        }
    }

    var body: some View {
        Form {
            if control.storeProblem != nil { settingsProblem }
            Section {
                ForEach(checks, id: \.title) { row($0) }
            } footer: {
                HStack {
                    Button("Run Setup Again…") { runSetupAgain() }
                    Button("Copy Diagnostics…") { copying = true }
                        .alert("Copy diagnostics?", isPresented: $copying) {
                            Button("Copy Summary") { copyDiagnostics(full: false) }
                                .keyboardShortcut(.defaultAction)
                            Button("Copy Full Report") { copyDiagnostics(full: true) }
                            Button("Cancel", role: .cancel) {}
                        } message: {
                            Text(
                                "The summary lists versions and status. The full report also includes your router address, app identifiers, data use and the last message. Review it before sharing."
                            )
                        }
                }
            }
            Section { removeRow }
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
        .fixedSize(horizontal: false, vertical: true)
        .alert(
            "Leash couldn't remove the extension",
            isPresented: Binding(
                get: { removalFailure != nil }, set: { if !$0 { removalFailure = nil } })
        ) {
            Button("OK") {}
        } message: {
            if removalFailure == .switchUnconfirmed {
                Text("Leash couldn't confirm the filter is off. Turn it off in System Settings, then try again.")
            } else {
                Text("macOS didn't accept the removal request. Try again and approve the request when asked.")
            }
        }
    }

    private func row(_ check: SetupCheck) -> some View {
        LabeledContent {
            HStack(spacing: 8) {
                let actions = [check.secondaryAction, check.action].compactMap { $0 }
                ForEach(actions, id: \.self) { action in
                    if running.contains(action) { ProgressView().controlSize(.small) }
                    Button(action.title) { perform(action) }
                        .accessibilityLabel(action.accessibilityLabel)
                        .disabled(disabled(action))
                }
            }
        } label: {
            HStack(spacing: 10) {
                HealthIcon(health: check.health)
                VStack(alignment: .leading, spacing: 2) {
                    Text(check.title)
                    Text(check.detail).font(.callout).foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(check.accessibilityLabel)
        }
    }

    private var removeRow: some View {
        LabeledContent {
            HStack(spacing: 8) {
                if removing { ProgressView().controlSize(.small) }
                Button("Remove…", role: .destructive) { confirmingRemoval = true }.disabled(extensionRequestRunning)
            }
        } label: {
            Text("Remove Leash from System Settings")
            Text("Stops counting and blocking everywhere. Your data plans and rules stay.")
        }
        .alert("Remove Leash from System Settings?", isPresented: $confirmingRemoval) {
            Button("Cancel", role: .cancel) {}.keyboardShortcut(.defaultAction)
            Button("Remove", role: .destructive) { remove() }
        } message: {
            let removal =
                "Leash stops counting and blocking on every network until you set it up again. Your data plans and rules stay."
            // An update still waiting there would put the extension back once approved.
            Text(
                control.setup.update == .waitingForApproval
                    ? "\(removal) Leave the waiting Leash update off in System Settings." : removal)
        }
    }

    /// The saved settings couldn't be read. Moved aside, Leash starts over. Stuck in place, nothing can be saved.
    private var settingsProblem: some View {
        let movedTo = control.setAsideURL
        let file = movedTo ?? ConfigurationFile.app?.url
        return Section {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Leash couldn't read its saved settings").bold()
                    Group {
                        if let movedTo {
                            Text(
                                "It moved them to \(movedTo.lastPathComponent). Leash keeps working until you change something."
                            )
                        } else {
                            Text(
                                "It couldn't move them aside, so it can't save changes. Move or delete \(file?.lastPathComponent ?? "the file"), then quit Leash and open it again."
                            )
                        }
                    }
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    if let file {
                        Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([file]) }
                    }
                }
            }
        }
    }

    private func perform(_ action: SetupCheck.Action) {
        switch action {
        case .openSystemSettings:
            SystemSettingsLink.openNetworkExtensions()
        case .showInFinder:
            NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
        case .reinstall, .install, .installAgain:
            run(action) { await control.setup.install() }
        case .turnOn:
            run(action) { await control.setEnabled(true) }
        case .turnOff:
            run(action) { await control.setEnabled(false) }
        case .retryCounting:
            run(action) {
                await control.retryPacketCounting()
                await control.refresh()
            }
        case .retryExtensionCheck, .retryConnection:
            run(action) { await control.retryConnection() }
        }
    }

    private func run(_ action: SetupCheck.Action, _ work: @escaping @MainActor () async -> Void) {
        running.insert(action)
        Task {
            await work()
            running.remove(action)
        }
    }

    private func runSetupAgain() {
        UserDefaults.standard.set(true, forKey: SetupView.checklistKey)
        WindowPresenter.show(.setup, using: openWindow)
    }

    private func copyDiagnostics(full: Bool) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(Diagnostics.text(control: control, full: full), forType: .string)
    }

    /// Turns the filter off first, so no enabled filter is left waiting on a removed extension.
    private func remove() {
        removing = true
        Task {
            removalFailure = await control.removeExtension()
            removing = false
        }
    }
}

/// A check's state as a symbol that differs by shape, never by colour alone.
private struct HealthIcon: View {
    let health: SetupCheck.Health

    var body: some View {
        Group {
            switch health {
            case .ok: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            case .problem: Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            case .unknown: Image(systemName: "questionmark.circle").foregroundStyle(.secondary)
            case .checking: ProgressView().controlSize(.small)
            }
        }
        .frame(width: 18, height: 18)
        .accessibilityHidden(true)
    }
}
