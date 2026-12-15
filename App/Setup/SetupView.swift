import LeashCore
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
    @AppStorage("setupSkippedPlan") private var savedSkip = false
    /// After the first Done, the login switch shows the real setting instead of turning it back on.
    @AppStorage("setupFinished") private var finishedBefore = false
    @Environment(\.dismissWindow) private var dismissWindow
    @State private var started = false
    @State private var choosingFor: UUID?
    @State private var drafts = NetworkPlanDrafts()
    @State private var chosenApps: Set<AppKey> = []
    @State private var loginChoice: Bool?
    @State private var notificationChoice: Bool?
    #if DEBUG
        @State private var demoSkip = false
    #endif

    private var skippedPlan: Bool {
        #if DEBUG
            if Demo.isOn { return demoSkip }
        #endif
        return savedSkip
    }

    private var notifications: SetupNotifications {
        if notifier.authorized { return .allowed(enabled: notifier.switches.notify) }
        return notifier.authorization == .notDetermined ? .undecided : .denied
    }

    private var done: [Bool] {
        [
            control.setup.phase == .active, control.filterCheck.health == .ok,
            skippedPlan || !control.configuration.plans.isEmpty,
        ]
    }

    private var needsFilterRecovery: Bool {
        control.setup.phase.needsFilterRecovery(filterEnabled: control.filterEnabled)
    }

    private var filterTitle: String {
        if needsFilterRecovery { return "The network filter is on" }
        return control.filterEnabled ? "Connect to Leash" : "Allow Leash to filter network content"
    }

    var body: some View {
        Group {
            if let choosingFor, control.policy(for: choosingFor) == .block,
                let plan = control.configuration.plans.first(where: { $0.id == choosingFor }),
                done.allSatisfy({ $0 })
            {
                ChooseAppsView(control: control, planID: plan.id, planName: plan.name, chosen: $chosenApps) {
                    self.choosingFor = nil
                }.id(plan.id)
            } else if done.allSatisfy({ $0 }) {
                SetupDoneView(
                    glyph: control.status.glyph,
                    openAtLogin: Binding(
                        get: { loginChoice ?? (!finishedBefore || SMAppService.mainApp.status == .enabled) },
                        set: { loginChoice = $0 }),
                    wantsNotifications: Binding(
                        get: { notifications.selection(notificationChoice, firstSetup: !finishedBefore) },
                        set: { notificationChoice = $0 }),
                    notifications: notifications, done: finish)
            } else if !started, !showsChecklist, !control.setup.isStarted, !needsFilterRecovery, !done.contains(true) {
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
            chosenApps = []
            loginChoice = nil
            notificationChoice = nil
            #if DEBUG
                demoSkip = false
            #endif
            drafts = NetworkPlanDrafts()
            showsChecklist = false
        }
    }

    private var checklist: some View {
        VStack(alignment: .leading, spacing: 16) {
            StepRow(
                number: 1,
                title: control.setup.phase == .checkFailed
                    ? "Check the Leash extension" : "Turn on Leash in System Settings",
                doneTitle: "The Leash extension is on",
                state: state(0)
            ) {
                ExtensionStep(setup: control.setup, later: postpone)
            }
            Divider()
            StepRow(
                number: 2, title: filterTitle, doneTitle: "The filter is on and responding",
                state: needsFilterRecovery ? .current : state(1)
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
                        chosenApps = []
                        if control.policy(for: id) == .block { choosingFor = id }
                    },
                    drafts: $drafts
                ) {
                    #if DEBUG
                        if Demo.isOn {
                            demoSkip = true
                            return
                        }
                    #endif
                    savedSkip = true
                }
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
