import LeashCore
import ServiceManagement
import SwiftUI
import UserNotifications

/// The Set Up Leash window: a welcome, then a three-step checklist read from the live state, then Done.
struct SetupView: View {
    static let postponedKey = "setupPostponed"
    static let finishedKey = "setupFinished"
    /// Set by Run Setup Again… in Settings, so the window skips the welcome until it closes.
    static let checklistKey = "setupShowsChecklist"
    /// A skipped plan counts as added, so step 3 stays done at the next launch.
    static let skippedPlanKey = "setupSkippedPlan"
    /// Every page but the welcome.
    private static let width: CGFloat = 380

    let control: FilterControl
    let notifier: Notifier
    @AppStorage(Self.postponedKey) private var postponed = false
    @AppStorage(Self.checklistKey) private var showsChecklist = false
    @AppStorage(Self.skippedPlanKey) private var savedSkip = false
    /// After the first Done, the login switch shows the real setting instead of turning it back on.
    @AppStorage(Self.finishedKey) private var finishedBefore = false
    @Environment(\.dismissWindow) private var dismissWindow
    @State private var started = false
    @State private var choosingFor: UUID?
    @State private var drafts = NetworkPlanDrafts()
    @State private var chosenApps: Set<AppKey> = []
    @State private var loginChoice: Bool?
    @State private var notificationChoice: Bool?
    #if DIRECT
        @State private var updateChoice: Bool?
    #endif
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

    private var checklist: SetupChecklist { control.setupChecklist(skippedPlan: skippedPlan) }

    private var needsFilterRecovery: Bool {
        control.setup.phase.needsFilterRecovery(filterEnabled: control.filterEnabled)
    }

    var body: some View {
        let checklist = checklist
        Group {
            if let choosingFor, control.policy(for: choosingFor) == .block,
                let plan = control.configuration.plans.first(where: { $0.id == choosingFor }),
                checklist.isDone
            {
                page(.asks) {
                    ChooseAppsView(control: control, planID: plan.id, planName: plan.name, chosen: $chosenApps) {
                        self.choosingFor = nil
                    }.id(plan.id)
                }
                // Its list gives way on a low screen, so the buttons stay in place.
                .fitsScreen(less: ScreenRoom.titleBar)
            } else if checklist.isDone {
                page(.walks) {
                    SetupDoneView(
                        glyph: control.status.glyph,
                        openAtLogin: Binding(
                            get: { loginChoice ?? (!finishedBefore || SMAppService.mainApp.status == .enabled) },
                            set: { loginChoice = $0 }),
                        wantsNotifications: Binding(
                            get: { notifications.selection(notificationChoice, firstSetup: !finishedBefore) },
                            set: { notificationChoice = $0 }),
                        notifications: notifications, checksForUpdates: updateSwitch, done: finish)
                }
            } else if !started, !showsChecklist, !control.setup.isStarted, !needsFilterRecovery, !checklist.isUnderWay {
                WelcomeView(notNow: postpone) { started = true }
            } else {
                steps(checklist.steps).padding([.horizontal, .bottom], 22).padding(.top, 5).frame(width: Self.width)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .keepsWindowOnScreen()
        .onAppear { control.surface(.setup, visible: true) }
        .onDisappear {
            control.surface(.setup, visible: false)
            choosingFor = nil
            chosenApps = []
            loginChoice = nil
            notificationChoice = nil
            #if DIRECT
                updateChoice = nil
            #endif
            #if DEBUG
                demoSkip = false
            #endif
            drafts = NetworkPlanDrafts()
            showsChecklist = false
        }
    }

    private func page<Content: View>(_ moment: SetupScene.Moment, @ViewBuilder content: () -> Content) -> some View {
        let content = content()
        return SetupPage(width: Self.width, sceneHeight: 168) {
            SetupScene(moment: moment, now: control.now)
        } content: {
            content.padding(22)
        }
    }

    private func steps(_ steps: [SetupChecklist.Step]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            StepRow(step: steps[0]) {
                ExtensionStep(setup: control.setup, later: postpone).padding(.bottom, 16)
            }
            Divider()
            StepRow(step: steps[1]) {
                FilterStep(control: control, later: postpone).padding(.bottom, 16)
            }
            Divider()
            StepRow(step: steps[2]) {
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

    /// The Done screen's update switch, nil in the App Store build.
    private var updateSwitch: Binding<Bool>? {
        #if DIRECT
            Binding(get: { checksForUpdates }, set: { updateChoice = $0 })
        #else
            nil
        #endif
    }

    #if DIRECT
        private var checksForUpdates: Bool {
            UpdateSession.setupSwitch(choice: updateChoice, saved: Updates.shared.savedAutomaticChecks)
        }
    #endif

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
        #if DIRECT
            Updates.shared.setAutomaticallyChecks(checksForUpdates)
        #endif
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
