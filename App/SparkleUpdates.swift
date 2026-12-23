#if DIRECT
    import AppKit
    import Combine
    import LeashCore
    import Sparkle
    import SwiftUI

    /// Finds, downloads and installs new versions of the direct download build. It never checks or downloads on a data plan unless the user asks.
    @MainActor @Observable
    final class Updates: NSObject, SPUUpdaterDelegate, SPUStandardUserDriverDelegate {
        static let shared = Updates()

        private(set) var canCheck = false
        private(set) var automaticallyChecks = false
        private(set) var automaticallyDownloads = false
        /// The automatic check choice Sparkle saved, nil until the user made one.
        private(set) var savedAutomaticChecks = Updates.readSavedChoice()
        private(set) var session = UpdateSession()
        @ObservationIgnored private var controller: SPUStandardUpdaterController?
        @ObservationIgnored private var watchers: Set<AnyCancellable> = []
        @ObservationIgnored private weak var control: FilterControl?
        /// Sparkle's install, held while the extension setup finishes.
        @ObservationIgnored private var postponedInstall: (() -> Void)?
        @ObservationIgnored private var postponeDeadline: Task<Void, Never>?
        private static let postponeLimit = Duration.seconds(60)

        /// Started once by a normal launch, never by the demo or a script, so nothing else reaches the network.
        func start(control: FilterControl) {
            guard controller == nil else { return }
            self.control = control
            let controller = SPUStandardUpdaterController(
                startingUpdater: false, updaterDelegate: self, userDriverDelegate: self)
            self.controller = controller
            let updater = controller.updater
            updater.publisher(for: \.canCheckForUpdates).sink { [weak self] in self?.canCheck = $0 }
                .store(in: &watchers)
            updater.publisher(for: \.automaticallyChecksForUpdates)
                .sink { [weak self] in
                    self?.automaticallyChecks = $0
                    self?.savedAutomaticChecks = Updates.readSavedChoice()
                }
                .store(in: &watchers)
            updater.publisher(for: \.automaticallyDownloadsUpdates)
                .sink { [weak self] in self?.automaticallyDownloads = $0 }
                .store(in: &watchers)
            controller.startUpdater()
            followNetwork()
        }

        /// Comes forward inside the user's click, since macOS activates Leash only then.
        func checkForUpdates() {
            guard let updater = controller?.updater else { return }
            session.userStartedCheck()
            WindowPresenter.comeForwardForAlert()
            updater.checkForUpdates()
        }

        func setAutomaticallyChecks(_ on: Bool) {
            guard let updater = controller?.updater else { return }
            updater.automaticallyChecksForUpdates = on
            savedAutomaticChecks = on
        }

        func setAutomaticallyDownloads(_ on: Bool) { controller?.updater.automaticallyDownloadsUpdates = on }

        // MARK: Data plans

        private var network: UpdateNetwork {
            guard let control else {
                return UpdateNetwork(
                    planKnown: false, onPlan: false, hasPlans: true, expensive: false, constrained: false)
            }
            return UpdateNetwork(
                status: control.status, snapshot: control.snapshot, hasPlans: !control.configuration.plans.isEmpty,
                pathExpensive: control.pathExpensive, pathConstrained: control.pathConstrained)
        }

        /// Runs a check refused on a data plan once the connection allows it, since Sparkle would otherwise wait a day.
        private func followNetwork() {
            let network = withObservationTracking {
                self.network
            } onChange: { [weak self] in
                DispatchQueue.main.async { self?.followNetwork() }
            }
            guard session.refusedCheck, let updater = controller?.updater else { return }
            if session.retryRefusedCheck(
                on: network, automaticChecks: updater.automaticallyChecksForUpdates,
                sessionRunning: updater.sessionInProgress)
            {
                updater.checkForUpdatesInBackground()
            }
        }

        /// Only a check the user started may run on a data plan. Every other kind waits.
        func updater(_ updater: SPUUpdater, mayPerform updateCheck: SPUUpdateCheck) throws {
            guard updateCheck != .updates, !UpdateSession.mayRunUnasked(on: network) else { return }
            session.refuseUnaskedCheck()
            throw NSError(
                domain: "me.sectiontn.leash.updates", code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Leash checks for updates when the Mac isn't on a data plan."])
        }

        /// The Mac can join a plan between finding an update and downloading it.
        func updater(
            _ updater: SPUUpdater, shouldProceedWithUpdate updateItem: SUAppcastItem, updateCheck: SPUUpdateCheck
        )
            throws
        {
            try self.updater(updater, mayPerform: updateCheck)
        }

        // MARK: Setup and quitting

        /// Setup's Done screen asks about automatic checks, so Sparkle's own question never shows.
        func updaterShouldPromptForPermissionToCheck(forUpdates updater: SPUUpdater) -> Bool { false }

        /// Read as Sparkle reads it, which also accepts a string such as "NO".
        private static func readSavedChoice() -> Bool? {
            switch UserDefaults.standard.object(forKey: automaticChecksKey) {
            case let value as NSNumber: value.boolValue
            case let value as String: (value as NSString).boolValue
            default: nil
            }
        }

        /// Sparkle's documented name for that setting, which its headers don't export.
        private static let automaticChecksKey = "SUEnableAutomaticChecks"

        /// Sparkle's installer quits Leash next. That quit leaves the filter as it is, whatever the quit choice.
        func updaterWillRelaunchApplication(_ updater: SPUUpdater) { session.willRelaunch() }

        func updater(_ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck, error: (any Error)?) {
            session.cycleFinished()
        }

        /// The install waits for an extension change to finish, at most a minute, so the new copy starts from a settled state.
        func updater(
            _ updater: SPUUpdater, shouldPostponeRelaunchForUpdate item: SUAppcastItem,
            untilInvokingBlock installHandler: @escaping () -> Void
        ) -> Bool {
            guard control?.setup.isChanging == true else { return false }
            postponedInstall = installHandler
            postponeDeadline = Task { [weak self] in
                try? await Task.sleep(for: Self.postponeLimit)
                guard !Task.isCancelled else { return }
                self?.resumeInstall()
            }
            waitForSetup()
            return true
        }

        private func waitForSetup() {
            guard postponedInstall != nil else { return }
            let changing = withObservationTracking {
                control?.setup.isChanging ?? false
            } onChange: {
                [weak self] in
                DispatchQueue.main.async { self?.waitForSetup() }
            }
            if !changing { resumeInstall() }
        }

        /// Sparkle's handler runs exactly once.
        private func resumeInstall() {
            guard let install = postponedInstall else { return }
            postponedInstall = nil
            postponeDeadline?.cancel()
            postponeDeadline = nil
            install()
        }

        // MARK: Reminders

        nonisolated var supportsGentleScheduledUpdateReminders: Bool { true }

        /// A scheduled update always shows as a reminder in Leash, since Sparkle's window would open behind other apps.
        nonisolated func standardUserDriverShouldHandleShowingScheduledUpdate(
            _ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool
        ) -> Bool { false }

        nonisolated func standardUserDriverWillHandleShowingUpdate(
            _ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState
        ) {
            let version = update.displayVersionString
            let userStarted = state.userInitiated
            MainActor.assumeIsolated {
                session.willShowUpdate(version: version, updaterShowsIt: handleShowingUpdate, userStarted: userStarted)
            }
        }

        nonisolated func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) {
            MainActor.assumeIsolated { session.userAttended() }
        }

        nonisolated func standardUserDriverWillFinishUpdateSession() {
            MainActor.assumeIsolated { session.sessionWillFinish() }
        }

        nonisolated func standardUserDriverWillShowModalAlert() {
            MainActor.assumeIsolated { WindowPresenter.comeForwardForAlert() }
        }

        /// Sparkle's alert window is ordered out without closing, so the Dock icon goes away here.
        nonisolated func standardUserDriverDidShowModalAlert() {
            MainActor.assumeIsolated { WindowPresenter.stayInMenuBarWithoutWindows() }
        }

        #if DEBUG
            /// The preview shows the menu item and, with `-LeashDemoUpdate`, a waiting update, without starting Sparkle.
            func showDemo() {
                canCheck = true
                automaticallyChecks = true
                savedAutomaticChecks = true
                guard CommandLine.arguments.contains("-LeashDemoUpdate") else { return }
                session.willShowUpdate(version: "1.1", updaterShowsIt: false, userStarted: false)
            }
        #endif
    }

    /// Check for Updates… in the More menu and the app menu.
    struct CheckForUpdatesButton: View {
        private let updates = Updates.shared

        var body: some View {
            Button("Check for Updates…") { updates.checkForUpdates() }
                .disabled(!updates.canCheck)
        }
    }

    /// The automatic check switch, in General settings and on setup's Done screen.
    struct AutomaticChecksToggle: View {
        @Binding var isOn: Bool

        var body: some View {
            Toggle(isOn: $isOn) {
                // Full width, so its switch lines up with the Done screen's other switches.
                Text("Check for updates automatically").frame(maxWidth: .infinity, alignment: .leading)
                Text("On a data plan, Leash checks only when you choose Check for Updates.")
            }
        }
    }

    /// The two update switches in General settings. Sparkle saves them, so they only change when the user flips one.
    struct UpdatesSettings: View {
        private let updates = Updates.shared

        var body: some View {
            AutomaticChecksToggle(
                isOn: Binding(get: { updates.automaticallyChecks }, set: { updates.setAutomaticallyChecks($0) }))
            Toggle(
                isOn: Binding(get: { updates.automaticallyDownloads }, set: { updates.setAutomaticallyDownloads($0) })
            ) {
                Text("Download updates automatically")
                Text("Leash installs them the next time it quits.")
            }
            .disabled(!updates.automaticallyChecks)
        }
    }

    /// News or a question about updates, laid out like the warnings it stands with.
    private struct UpdateBox<Actions: View>: View {
        let symbol: String
        let title: String
        var text = ""
        /// In a window the buttons stand beside the words.
        let isWide: Bool
        @ViewBuilder let actions: () -> Actions

        var body: some View {
            HStack(alignment: isWide ? .center : .top, spacing: isWide ? 12 : 8) {
                Image(systemName: symbol)
                    .font(.title3)
                    .foregroundStyle(.tint)
                    .frame(width: 24)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).bold()
                    if !text.isEmpty { Text(text).font(.callout).foregroundStyle(.secondary) }
                    if !isWide { actions().lightPill().padding(.top, 5) }
                }
                .fixedSize(horizontal: false, vertical: true)
                if isWide {
                    Spacer(minLength: 12)
                    actions().lightPill()
                }
            }
            .modifier(Boxed())
        }
    }

    /// A new version found on its own, shown with the popover's and the window's warnings.
    struct UpdateBanner: View {
        var isWide = false
        private let updates = Updates.shared

        var body: some View {
            if let version = updates.session.availableVersion {
                UpdateBox(symbol: "arrow.down.circle", title: "Leash \(version) is available", isWide: isWide) {
                    Button("Show Update…") { updates.checkForUpdates() }
                }
            }
        }
    }

    /// Asks about automatic checks when setup's Done screen never got an answer, inside the user's own click.
    struct AutomaticChecksBanner: View {
        let control: FilterControl
        var isWide = false
        private let updates = Updates.shared

        var body: some View {
            if UpdateSession.asksInBanner(
                saved: updates.savedAutomaticChecks, status: control.status, setupOpen: control.isShowing(.setup))
            {
                UpdateBox(
                    symbol: "arrow.triangle.2.circlepath", title: "Check for updates automatically?",
                    text: "On a data plan, Leash checks only when you choose Check for Updates.", isWide: isWide
                ) {
                    // Large text stacks the two buttons instead of cutting their titles.
                    ViewThatFits(in: .horizontal) {
                        HStack { buttons }
                        VStack(alignment: .leading) { buttons }
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Automatic update checks")
            }
        }
    }

    extension AutomaticChecksBanner {
        @ViewBuilder fileprivate var buttons: some View {
            Button("Check Automatically") { updates.setAutomaticallyChecks(true) }
            Button("Don't Check") { updates.setAutomaticallyChecks(false) }
        }
    }

    /// Sparkle's license and the licenses of the code it includes.
    struct AcknowledgmentsButton: View {
        @State private var showing = false

        var body: some View {
            LabeledContent("Leash updates itself with Sparkle.") {
                Button("Acknowledgments…") { showing = true }
                    .sheet(isPresented: $showing) {
                        TextSheet(
                            title: "Acknowledgments",
                            text: bundledText("SparkleLicense")
                                ?? "Leash couldn't open the acknowledgments. Reinstall the app to restore the missing file."
                        )
                    }
            }
        }
    }
#endif
