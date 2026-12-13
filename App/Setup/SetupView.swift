import ServiceManagement
import SwiftUI
import UserNotifications

/// The Set Up Leash window: a welcome, then a three-step checklist read from the live state, then Done.
struct SetupView: View {
    static let postponedKey = "setupPostponed"
    /// Set by Run Setup Again… in Settings, so the window skips the welcome until it closes.
    static let checklistKey = "setupShowsChecklist"

    let control: FilterControl
    let notifier: Notifier
    @AppStorage(Self.postponedKey) private var postponed = false
    @AppStorage(Self.checklistKey) private var showsChecklist = false
    /// A skip counts as finished, so step 3 stays done at the next launch.
    @AppStorage("setupSkippedPlan") private var skippedPlan = false
    /// After the first Done, the login switch shows the real setting instead of turning it back on.
    @AppStorage("setupFinished") private var finishedBefore = false
    @Environment(\.dismissWindow) private var dismissWindow
    @State private var started = false
    @State private var choosingFor: UUID?

    private var done: [Bool] {
        [
            control.setup.phase == .active, control.filterEnabled,
            skippedPlan || !control.configuration.plans.isEmpty,
        ]
    }

    var body: some View {
        Group {
            if let choosingFor, control.policy(for: choosingFor) == .block,
                let plan = control.configuration.plans.first(where: { $0.id == choosingFor }),
                done.allSatisfy({ $0 })
            {
                ChooseAppsView(control: control, planID: plan.id, planName: plan.name) { self.choosingFor = nil }
                    .id(plan.id)
            } else if done.allSatisfy({ $0 }) {
                SetupDoneView(
                    glyph: control.status.glyph,
                    openAtLogin: !finishedBefore || SMAppService.mainApp.status == .enabled,
                    notify: notifier.authorized
                        ? notifier.switches.notify : !finishedBefore && notifier.authorization == .notDetermined,
                    permissionDenied: notifier.authorization == .denied, done: finish)
            } else if !started, !showsChecklist, !control.setup.isStarted, !done.contains(true) {
                WelcomeView(notNow: postpone) { started = true }
            } else {
                checklist
            }
        }
        .padding(20)
        .frame(width: 380)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { control.surface(.setup, visible: true) }
        .onDisappear {
            control.surface(.setup, visible: false)
            choosingFor = nil
            showsChecklist = false
        }
    }

    private var checklist: some View {
        VStack(alignment: .leading, spacing: 16) {
            StepRow(
                number: 1, title: "Turn on Leash in System Settings", doneTitle: "Leash is turned on", state: state(0)
            ) {
                ExtensionStep(setup: control.setup, later: postpone)
            }
            Divider()
            StepRow(
                number: 2, title: "Allow Leash to filter network content", doneTitle: "Leash is allowed",
                state: state(1)
            ) {
                FilterStep(control: control, later: postpone)
            }
            Divider()
            StepRow(
                number: 3, title: "Add your data plan",
                doneTitle: control.configuration.plans.isEmpty ? "Skipped for now" : "Your data plan is added",
                state: state(2)
            ) {
                PlanStep(
                    control: control,
                    marked: { id in
                        if control.policy(for: id) == .block { choosingFor = id }
                    }
                ) { skippedPlan = true }
            }
        }
    }

    /// The first step that isn't done is the current one.
    private func state(_ index: Int) -> StepState {
        if done[index] { return .done }
        return done[..<index].allSatisfy({ $0 }) ? .current : .later
    }

    private func postpone() {
        postponed = true
        dismissWindow(id: WindowID.setup.rawValue)
    }

    private func finish(openAtLogin: Bool, notify: Bool) {
        #if DEBUG
            // The demo leaves the login item and the saved setup state as they are.
            if Demo.isOn { return dismissWindow(id: WindowID.setup.rawValue) }
        #endif
        do {
            if openAtLogin {
                try SMAppService.mainApp.register()
            } else if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            FileHandle.standardError.write(Data("leash: open at login wasn't changed: \(error)\n".utf8))
        }
        finishedBefore = true
        postponed = false
        dismissWindow(id: WindowID.setup.rawValue)
        if notifier.authorized {
            notifier.switches.notify = notify
        } else if notify && notifier.authorization == .notDetermined {
            Task { await notifier.requestPermission() }
        }
    }
}
