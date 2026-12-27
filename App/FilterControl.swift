import AppKit
import LeashCore
import Network
import NetworkExtension

/// Turns the filter on and off, keeps the extension's configuration in step, and gathers what the app's status needs.
@MainActor @Observable
final class FilterControl {
    /// Leash itself, as signed by this copy's team.
    nonisolated static let ownKey = LeashItself.key(team: CodeSigning.ownTeamIdentifier())
    /// Leash's key while the extension never cuts it, so its row can't be changed. Nil with an older extension.
    var leash: AppKey? { snapshot?.alwaysAllowed(Self.ownKey) }
    /// The last thing that happened, for the diagnostics and the scripts.
    private(set) var lastMessage = "Idle"
    /// The last snapshot that arrived. It stays while the extension can't be reached, with its time.
    private(set) var snapshot: FilterSnapshot?
    private(set) var snapshotTime: Date?
    /// Nil until the first snapshot call answers or fails.
    private var connection = FilterConnection()
    var reachable: Bool? { connection.reachable }
    private(set) var removingExtension = false
    var filterCheck: SetupCheck {
        .filter(
            configured: filterConfigured, enabled: filterEnabled,
            extensionActive: setup.isChanging && !setup.replacesActive ? nil : setup.isActive, reachable: reachable)
    }
    /// `skippedPlan` is the answer the setup window keeps when the user adds no plan.
    func setupChecklist(skippedPlan: Bool) -> SetupChecklist {
        SetupChecklist(
            phase: setup.phase, filterEnabled: filterEnabled, filterHealth: filterCheck.health,
            hasPlan: !configuration.plans.isEmpty, skippedPlan: skippedPlan)
    }
    private(set) var configuration: FilterConfiguration
    private(set) var filterEnabled = false
    private(set) var turnedOffByLeash = false
    @ObservationIgnored var afterRefresh: (@MainActor () -> Void)?
    /// The filter has a saved configuration, so it was set up at least once. Nil until the filter settings are read.
    private(set) var filterConfigured: Bool?
    /// The user clicked Don't Allow on Apple's prompt the last time the filter was turned on.
    private(set) var filterDeclined = false
    private(set) var connected = true
    #if DIRECT
        /// macOS marks the connection as costly or in Low Data Mode, so update checks nobody asked for wait.
        private(set) var pathExpensive = false
        private(set) var pathConstrained = false
    #endif
    /// Moves on every refresh, so a pause shows as over when its time comes.
    private(set) var now = Date()
    /// Set when the saved configuration couldn't be read. The extension keeps its plan until the user edits one.
    private(set) var storeProblem: String?
    /// Where the unreadable configuration was moved.
    private(set) var setAsideURL: URL?
    /// Why the last change couldn't be saved, kept until a save works.
    private(set) var saveProblem: String?
    let setup = ExtensionSetup()
    let client = FilterClient()
    /// A second connection for calls the status doesn't need, so their failures and timeouts never drop `client`'s.
    private let queries = FilterClient()
    /// dev.sh launches the app with arguments. Then only those run, so the app can't undo a timed revert.
    let scripted = CommandLine.arguments.dropFirst().contains { $0.hasPrefix("--") }
    private let file: ConfigurationFile?
    @ObservationIgnored private var managerQueue: Task<Void, Never>?
    @ObservationIgnored private var filterSettingsUnread = false
    @ObservationIgnored private var addingData: Set<TopUpTarget> = []
    @ObservationIgnored private var packetFiltering: Bool?
    /// A packet switch that failed is tried again only when the wanted state or the filter changes.
    @ObservationIgnored private var failedPacketSwitch: Bool?
    @ObservationIgnored private var packetSwitch = PacketSwitch()
    @ObservationIgnored private var filterObserver: (any NSObjectProtocol)?
    @ObservationIgnored private var pathMonitor: NWPathMonitor?
    @ObservationIgnored private var poller: Task<Void, Never>?
    @ObservationIgnored private var visible: Set<Surface> = []
    var surfaceVisible: Bool { !visible.isEmpty }
    @ObservationIgnored private var sleeper: Task<Void, Never>?
    @ObservationIgnored private var lastExtensionCheck: Date?
    #if DEBUG
        @ObservationIgnored private var demoUnreachable =
            Demo.isOn
            && (Demo.state == .unreachable || CommandLine.arguments.contains("-LeashDemoUnreachable"))
        @ObservationIgnored private var demoStatistics =
            Demo.isOn && CommandLine.arguments.contains("-LeashDemoStatistics")
    #endif

    var status: LeashStatus {
        LeashStatus(
            StatusInputs(
                extensionPhase: setup.phase, filterConfigured: filterConfigured, filterEnabled: filterEnabled,
                reachable: reachable, snapshot: snapshot, configuration: configuration, connected: connected,
                leash: leash),
            now: now, calendar: .leash, name: { AppPresentation.of($0).name })
    }

    /// The last snapshot arrived today, so its figures can say "today".
    var snapshotIsToday: Bool {
        snapshotTime.map { Calendar.leash.isDate($0, inSameDayAs: now) } ?? false
    }

    /// The plan figures from the last snapshot, for states that show the numbers from before they began.
    var lastDigest: PlanDigest? {
        snapshot.flatMap {
            PlanDigest(
                snapshot: $0, configuration: configuration, now: now, calendar: .leash, leash: leash,
                name: { AppPresentation.of($0).name })
        }
    }

    /// An unreadable store is moved aside, or kept and never saved over when it can't be moved.
    init() {
        #if DEBUG
            if Demo.isOn {
                configuration = Demo.configuration
                file = nil
                setup.log = { [weak self] in self?.say($0) }
                return
            }
        #endif
        // A history query needs only the extension's snapshot and never repairs local settings.
        var file = CommandLine.arguments.dropFirst().first == "--history" ? nil : ConfigurationFile.app
        var problem: String?
        do {
            configuration = try file?.load() ?? .empty
        } catch {
            configuration = .empty
            if let aside = try? file?.setAside() {
                setAsideURL = aside
                problem = "Leash couldn't read its saved settings and moved them to \(aside.lastPathComponent)."
            } else {
                problem =
                    "Leash couldn't read its saved settings and won't save over them. Move or delete \(file?.url.path ?? "the file")."
                file = nil
            }
        }
        self.file = file
        storeProblem = problem
        setup.didInstall = { [weak self] version, previous in
            guard let self, let version else { return }
            connection.install(version, replacing: previous)
            selectService(FilterClient.target(for: version))
        }
        setup.didFind = { [weak self] version, name in
            guard let self else { return }
            let target = FilterClient.target(for: connection.target(for: version), registeredName: name)
            guard client.target != target else { return }
            connection.follow(target?.version)
            selectService(target)
        }
        setup.log = { [weak self] in self?.say($0) }
        if let problem { say(problem) }
    }

    /// Runs the arguments scripts/dev.sh passes, in order, and quits after --quit.
    func runArguments(_ arguments: [String]) async {
        #if DEBUG
            if Demo.isOn {
                say("the demo runs no script arguments")
                if arguments.contains("--quit") { NSApplication.shared.terminate(nil) }
                return
            }
        #endif
        var remaining = arguments.dropFirst().makeIterator()
        commands: while let argument = remaining.next() {
            if setup.phase == .unknown,
                ["--ping", "--history", "--snapshot", "--configure-json", "--used-so-far"].contains(argument)
            {
                await setup.check()
            }
            switch argument {
            case "--activate", "--activate-older":
                setup.allowsOlder = argument == "--activate-older"
                await setup.install()
                guard setup.phase == .active, setup.update == nil else { break commands }
            case "--deactivate":
                guard await removeExtension() == nil, setup.phase == .notInstalled else { break commands }
            case "--enable": await setEnabled(true)
            case "--disable": await setEnabled(false)
            case "--ping": await ping()
            case "--packets": await setPacketFiltering(remaining.next() == "on")
            case "--configure-json": await configure(json: remaining.next() ?? "")
            case "--snapshot": await printSnapshot()
            case "--history":
                await printHistory(days: Int(remaining.next() ?? "") ?? 0)
            case "--used-so-far":
                await refresh()
                // An infinite or huge figure would trap when it turns into bytes.
                guard let gigabytes = Double(remaining.next() ?? ""), gigabytes.isFinite,
                    (0...1_000_000).contains(gigabytes)
                else {
                    say("--used-so-far needs gigabytes")
                    break
                }
                guard let planID = snapshot?.planID else {
                    say("used so far wasn't set: no plan on this network")
                    break
                }
                await setUsedSoFar(Bytes((gigabytes * Double(Bytes.gigabyte)).rounded()), planID: planID)
            default: break
            }
        }
        if arguments.contains("--quit") { NSApplication.shared.terminate(nil) }
    }

    // MARK: Live state

    private var usingDemo: Bool {
        #if DEBUG
            Demo.isOn
        #else
            false
        #endif
    }

    /// Reads the filter, extension and network, then polls every second while a surface shows, else every five.
    func start() {
        guard poller == nil else { return }
        #if DEBUG
            if Demo.isOn {
                setup.showDemo()
                filterEnabled = Demo.state != .off && Demo.isAllowed
                filterConfigured = Demo.isAllowed
                filterDeclined = Demo.setup == .declined
                connected = Demo.state != .offline
                if Demo.state == .unreachable {
                    snapshot = Demo.snapshot(for: configuration, at: now)
                    snapshotTime = now
                }
            }
        #endif
        if !usingDemo {
            followFilterChanges()
            followPath()
        }
        poller = Task { [weak self] in
            if self?.usingDemo == false {
                self?.setup.updatesAtLaunch = true
                await self?.loadState()
                await self?.setup.check()
            }
            while !Task.isCancelled {
                guard let self else { return }
                await self.refresh()
                await self.waitForNextRefresh()
            }
        }
    }

    func isShowing(_ surface: Surface) -> Bool { visible.contains(surface) }

    /// The first surface to appear gets fresh numbers at once.
    func surface(_ surface: Surface, visible isVisible: Bool) {
        if isVisible {
            // The first frame reads the clock too, so a pause that just ended never shows as running.
            now = Date()
            if visible.isEmpty { sleeper?.cancel() }
            visible.insert(surface)
        } else {
            visible.remove(surface)
        }
    }

    /// One sleep per interval, cut short when a surface appears.
    private func waitForNextRefresh() async {
        let interval: Duration = visible.isEmpty ? .seconds(5) : .seconds(1)
        let sleep = Task { _ = try? await Task.sleep(for: interval) }
        sleeper = sleep
        await sleep.value
        sleeper = nil
    }

    /// Reads the extension's state again, at most every ten seconds, until macOS reports it on.
    private func checkExtension() {
        guard lastExtensionCheck.map({ Date().timeIntervalSince($0) >= 10 }) ?? true else { return }
        lastExtensionCheck = Date()
        Task { await setup.check() }
    }

    private func followPath() {
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            let satisfied = path.status == .satisfied
            #if DIRECT
                let expensive = path.isExpensive
                let constrained = path.isConstrained
            #endif
            MainActor.assumeIsolated {
                self?.connected = satisfied
                #if DIRECT
                    self?.pathExpensive = expensive
                    self?.pathConstrained = constrained
                #endif
            }
        }
        monitor.start(queue: .main)
        pathMonitor = monitor
    }

    // MARK: Filter

    func retryConnection() async {
        #if DEBUG
            if Demo.isOn { demoUnreachable = false }
        #endif
        if !usingDemo { await setup.check() }
        await refresh()
    }

    private func selectService(_ target: FilterServiceTarget?) {
        client.select(target)
        queries.select(target)
        sleeper?.cancel()
    }

    private func recheckConnection() {
        packetSwitch.restart()
        connection.reset()
        client.reconnect()
        queries.reconnect()
        sleeper?.cancel()
    }

    /// Confirm the switch from macOS before asking it to remove the provider.
    func removeExtension() async -> ExtensionSetup.RemovalFailure? {
        guard !removingExtension, !setup.isChanging else { return .requestFailed }
        removingExtension = true
        defer { removingExtension = false }
        let failure = await setup.uninstall {
            await loadState()
            guard !filterSettingsUnread else { return false }
            if filterEnabled {
                await setEnabled(false)
                await loadState()
            }
            return !filterSettingsUnread && !filterEnabled
        }
        if failure == nil, setup.phase == .notInstalled {
            connection.removed()
            selectService(nil)
        }
        return failure
    }

    /// Keeps the saved provider configuration, so turning the filter on doesn't reset packet filtering.
    func setEnabled(_ enabled: Bool) async {
        guard !enabled || !removingExtension else { return }
        #if DEBUG
            if Demo.isOn {
                filterEnabled = enabled
                if enabled { filterConfigured = true }
                turnedOffByLeash = !enabled
                return
            }
        #endif
        await managed {
            guard !enabled || !self.removingExtension else { return }
            let manager = NEFilterManager.shared()
            do {
                try await manager.loadFromPreferences()
                if enabled {
                    let provider = manager.providerConfiguration ?? NEFilterProviderConfiguration()
                    provider.filterSockets = true
                    provider.filterDataProviderBundleIdentifier = LeashIDs.filterBundleID
                    manager.providerConfiguration = provider
                    manager.localizedDescription = "Leash"
                }
                manager.isEnabled = enabled
                try await manager.saveToPreferences()
                if enabled && !self.filterEnabled { self.recheckConnection() }
                self.filterEnabled = enabled
                self.turnedOffByLeash = !enabled
                self.filterConfigured = manager.providerConfiguration != nil
                self.filterDeclined = false
                self.packetFiltering = manager.providerConfiguration?.filterPackets
                self.failedPacketSwitch = nil
                self.say(enabled ? "filter enabled" : "filter disabled")
            } catch {
                let nsError = error as NSError
                self.filterDeclined =
                    enabled && nsError.domain == NEFilterErrorDomain
                    && nsError.code == NEFilterManagerError.configurationPermissionDenied.rawValue
                self.say("filter \(enabled ? "enable" : "disable") failed: \(error)")
            }
        }
    }

    /// Saves `filterPackets` only when it changes, so joining the same network twice costs nothing.
    func setPacketFiltering(_ on: Bool) async {
        #if DEBUG
            if Demo.isOn { return }
        #endif
        await managed {
            guard !self.removingExtension else { return }
            let manager = NEFilterManager.shared()
            do {
                try await manager.loadFromPreferences()
                guard let provider = manager.providerConfiguration else {
                    return self.say("packet counting needs the filter enabled first")
                }
                self.packetFiltering = provider.filterPackets
                self.failedPacketSwitch = nil
                guard provider.filterPackets != on else { return }
                provider.filterPackets = on
                provider.filterPacketProviderBundleIdentifier = on ? LeashIDs.filterBundleID : nil
                manager.providerConfiguration = provider
                try await manager.saveToPreferences()
                self.packetFiltering = on
                self.say(on ? "packet counting on" : "packet counting off")
            } catch {
                self.failedPacketSwitch = on
                self.say("packet counting switch failed: \(error)")
            }
        }
    }

    /// The statistics warning's Try Again: switches packet filtering off and on, even after a failure.
    func retryPacketCounting() async {
        #if DEBUG
            if Demo.isOn {
                demoStatistics = false
                await refresh()
                return
            }
        #endif
        failedPacketSwitch = nil
        await setPacketFiltering(false)
        await setPacketFiltering(true)
    }

    /// A read that fails keeps what was known and is tried again, so a set-up Mac never looks like a fresh install.
    func loadState() async {
        #if DEBUG
            if Demo.isOn { return }
        #endif
        await managed {
            let manager = NEFilterManager.shared()
            do {
                try await manager.loadFromPreferences()
            } catch {
                self.filterSettingsUnread = true
                return self.say("filter settings weren't read: \(error)")
            }
            self.filterSettingsUnread = false
            if manager.isEnabled && !self.filterEnabled { self.recheckConnection() }
            self.filterEnabled = manager.isEnabled
            if manager.isEnabled { self.turnedOffByLeash = false }
            self.filterConfigured = manager.providerConfiguration != nil
            self.packetFiltering = manager.providerConfiguration?.filterPackets
        }
    }

    /// Follows filter changes made outside the app, such as the switch in System Settings.
    func followFilterChanges() {
        guard filterObserver == nil else { return }
        filterObserver = NotificationCenter.default.addObserver(
            forName: .NEFilterConfigurationDidChange, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in await self?.loadState() }
        }
    }

    /// Sends the configuration to a new connection or a restarted extension, and counts packets only on a plan.
    func refresh() async {
        defer { afterRefresh?() }
        now = Date()
        #if DEBUG
            if Demo.isOn {
                let check = connection.beginCheck()
                if Demo.setup == .connecting { return }
                if demoUnreachable {
                    _ = connection.finish(check, reachable: false)
                    return
                }
                var sample = Demo.snapshot(for: configuration, at: now)
                if demoStatistics, sample.counting == .packets { sample.counting = .statistics }
                snapshot = sample
                snapshotTime = now
                _ = connection.finish(check, reachable: true)
                return
            }
        #endif
        if filterSettingsUnread { await loadState() }
        let check = connection.beginCheck()
        do {
            let verifiedService: UInt64?
            if connection.expectedBuild != nil {
                let reply = try await client.ping()
                guard connection.accepts(reply, for: check) else { throw FilterClient.ClientError.noService }
                verifiedService = client.generation
            } else {
                verifiedService = nil
            }
            if client.needsResync, storeProblem == nil {
                guard try await send() else { return }
            }
            guard connection.isCurrent(check) else { return }
            var snapshot = try await client.snapshot()
            guard connection.isCurrent(check) else { return }
            if let verifiedService, verifiedService != client.generation { throw FilterClient.ClientError.noService }
            // An extension with no configuration has nothing to lose, even to an empty one.
            if !snapshot.configured {
                guard try await send(), connection.isCurrent(check) else { return }
                snapshot = try await client.snapshot()
                if let verifiedService, verifiedService != client.generation {
                    throw FilterClient.ClientError.noService
                }
            }
            guard connection.finish(check, reachable: true) else { return }
            self.snapshot = snapshot
            snapshotTime = Date()
            // An approval made while Leash runs, or an update from elsewhere, shows once the extension answers.
            if setup.isActive != true || setup.needsRecheck { checkExtension() }
            if let wanted = packetSwitch.change(for: snapshot, at: Date()), filterEnabled, packetFiltering != wanted,
                failedPacketSwitch != wanted
            {
                await setPacketFiltering(wanted)
            }
        } catch {
            // The extension may have been turned off, so its state is read again once on the way in.
            let wasReachable = reachable
            guard connection.finish(check, reachable: false) else { return }
            packetSwitch.restart()
            if connection.expectedBuild != nil { client.reconnect() }
            if wasReachable != false {
                await setup.check()
            } else {
                // A different version can become active while the app is waiting for a reply.
                checkExtension()
            }
        }
    }

    private func send() async throws -> Bool {
        try await client.setConfiguration(configuration)
    }

    // MARK: History

    func periodSource(for plan: Plan, at date: Date) -> PeriodSource {
        PeriodSource(plan: plan, snapshot: reachable == true ? snapshot : nil, now: date, calendar: .leash)
    }

    private func historySnapshot() async -> FilterSnapshot? {
        #if DEBUG
            if Demo.isOn { return snapshot }
        #endif
        return try? await queries.snapshot()
    }

    /// A plan's saved usage. A failure here never changes `reachable`: only the status poll decides that.
    func history(_ request: HistoryRequest, from source: FilterSnapshot? = nil) async -> Result<
        UsageHistory, HistoryFailure
    > {
        #if DEBUG
            if Demo.isOn { return await Demo.answer(request, configuration: configuration, at: now) }
        #endif
        if let failure = HistoryFailure.beforeSending(to: source ?? snapshot) { return .failure(failure) }
        do {
            return .success(try await queries.history(request))
        } catch FilterClient.ClientError.refused(let reason) {
            return .failure(.refused(reason))
        } catch {
            return .failure(.unreachable)
        }
    }

    // MARK: Plan and rules

    var newAppPolicy: NewAppPolicy { policy(for: nil) }

    func policy(for plan: UUID?) -> NewAppPolicy {
        configuration.policy(for: plan, snapshot: snapshot)
    }

    func setNewApps(_ policy: NewAppPolicy, allowing choices: [UUID: Set<AppKey>] = [:]) async {
        guard snapshot?.followsNewAppPolicy != false, policy != configuration.newApps else { return }
        var next = configuration
        next.newApps = policy
        next.keepAllowed(choices, changingFrom: configuration, snapshot: snapshot, leash: leash)
        await apply(next)
        await refresh()
    }

    func unruledUsageToday(for plan: Plan, on date: Date, source: PeriodSource) async -> [AppUsage]? {
        let calendar = Calendar.leash
        guard reachable == true, let snapshot, let day = calendar.dateInterval(of: .day, for: date) else { return nil }
        let usage: [AppUsage]
        switch source {
        case .live:
            guard snapshot.planID == plan.id, snapshotIsToday else { return nil }
            usage = snapshot.apps.map { AppUsage(app: $0.app, totals: $0.today) }
        case .history:
            guard periodSource(for: plan, at: date) == source,
                case .success(let history) = await history(
                    HistoryRequest(planID: plan.id, from: day.start, to: day.end)),
                let latest = await historySnapshot(),
                source == PeriodSource(plan: plan, snapshot: latest, now: date, calendar: calendar)
            else { return nil }
            usage = history.apps
        case .offline, .saving, .storageFailed, .unsupported:
            return nil
        }
        return configuration.unruledUsage(usage, plan: plan.id, leash: leash)
    }

    /// Apple's basics start Essential. Debug builds also allow Claude Code, so development keeps working.
    @discardableResult
    func markPlan(_ network: NetworkID, draft: PlanDraft, marked: ((UUID) -> Void)? = nil) async -> UUID? {
        guard reachable == true, snapshot?.network == network else { return nil }
        guard !configuration.plans.contains(where: { $0.covers(network) }) else {
            say("this network already has a plan")
            return nil
        }
        guard draft.newApps == nil || snapshot?.followsPlanPolicy == true,
            let plan = draft.newPlan(on: network, at: Date())
        else { return nil }
        var rules: [AppKey: AppRule] = [:]
        for app in AppleBasics.essentials { rules[app] = AppRule(state: .essential) }
        #if DEBUG
            for app in Self.allowedFromTheStart { rules[app] = AppRule(state: .allowed) }
        #endif
        var next = configuration
        next.plans.append(plan)
        next.rules[plan.id] = rules
        await apply(next) { marked?(plan.id) }
        await refresh()
        return configuration.plans.contains { $0.id == plan.id } ? plan.id : nil
    }

    /// Recheck a carrier figure against the draft dates before saving any part of the edit.
    func editPlan(
        _ original: Plan, draft: PlanDraft, removing networks: Set<NetworkID>, source: PeriodSource,
        allowing choices: [UUID: Set<AppKey>], saved: () -> Void
    ) async -> PlanEditFailure? {
        func failed(_ reason: PlanEditFailure) -> PlanEditFailure {
            say("plan edit failed: \(reason)")
            return reason
        }
        guard draft.isValid() else { return failed(.invalidFields) }
        guard configuration.plans.contains(original) else { return failed(.planChanged) }
        let requested = Date()
        var edited = draft.revising(original, now: requested, calendar: .leash)
        var liveCorrection: Bytes?
        if let used = draft.used() {
            func checkUsage(at date: Date) -> PlanEditFailure? {
                guard draft.usageMatches(edited, at: date, calendar: .leash) else { return .periodChanged }
                return periodSource(for: edited, at: date).correctionFailure(since: source)
            }
            if let reason = checkUsage(at: requested) { return failed(reason) }
            switch source {
            case .live:
                guard let latest = await historySnapshot(), latest.configured else { return failed(.offline) }
                guard latest.planID == edited.id else { return failed(.networkChanged) }
                guard latest.storage == .saved else { return failed(.usageStorage) }
                guard let period = latest.period else { return failed(.unsupportedUsage) }
                if draft.usagePeriod?.matches(period, calendar: .leash) == true {
                    let correction = UsageCorrection.reaching(used, period: period, todayTotal: latest.todayTotal.total)
                    edited = edited.with(correction: correction)
                } else {
                    liveCorrection = used
                }
            case .history(let query):
                let history: UsageHistory
                switch await self.history(query.request) {
                case .success(let result): history = result
                case .failure(let error): return failed(PlanEditFailure(history: error))
                }
                let latest = await historySnapshot()
                let checked = Date()
                guard
                    let corrected = query.read(history).correcting(
                        edited, to: used, snapshot: latest, now: checked, calendar: .leash)
                else {
                    let current = PeriodSource(plan: edited, snapshot: latest, now: checked, calendar: .leash)
                    return failed(current.correctionFailure(since: source) ?? .usageChanged)
                }
                edited = corrected
            case .offline, .unsupported, .saving, .storageFailed:
                return failed(source.correctionFailure(since: source) ?? .usageChanged)
            }
            if let reason = checkUsage(at: Date()) { return failed(reason) }
        }
        var next = configuration
        guard let index = next.plans.firstIndex(of: original) else { return failed(.planChanged) }
        guard edited.newApps == original.newApps || snapshot?.followsPlanPolicy == true else {
            return failed(snapshot == nil ? .offline : .unsupportedPolicy)
        }
        guard networks.isSubset(of: original.networks) else { return failed(.planChanged) }
        guard networks.isEmpty || networks != original.networks else { return failed(.lastNetwork) }
        next.plans[index] =
            liveCorrection == nil ? edited.with(networks: edited.networks.subtracting(networks)) : edited
        next.keepAllowed(choices, changingFrom: configuration, snapshot: snapshot, leash: leash)
        var didSave = false
        await apply(next) {
            didSave = true
            if liveCorrection == nil { saved() }
        }
        guard didSave else { return .saveFailed }
        await refresh()
        guard let liveCorrection else { return nil }

        // Confirm the new period's count before removing the current network or closing the editor.
        var deferred = PendingUsed()
        deferred.hold(liveCorrection, for: edited, at: requested, calendar: .leash)
        let incomplete = PlanEditFailure.incompleteEdit(removingNetworks: !networks.isEmpty)
        var final = configuration
        guard
            deferred.finishEdit(
                of: edited, in: &final, removing: networks, snapshot: reachable == true ? snapshot : nil,
                at: Date(), calendar: .leash)
        else { return failed(incomplete) }
        didSave = false
        await apply(final) {
            didSave = true
            saved()
        }
        guard didSave else { return incomplete }
        await refresh()
        return nil
    }

    /// Match the active plan to a carrier total using the extension's live count.
    func setUsedSoFar(_ used: Bytes, planID: UUID) async {
        guard let snapshot, reachable == true else {
            return say("used so far wasn't set: Leash can't reach its extension")
        }
        guard snapshot.planID == planID, let period = snapshot.period else {
            return say("used so far wasn't set: this Mac isn't on that plan's network")
        }
        guard snapshot.storage == .saved else {
            return say("used so far wasn't set: Leash couldn't verify the usage count")
        }
        let correction = UsageCorrection.reaching(used, period: period, todayTotal: snapshot.todayTotal.total)
        await update { configuration in
            guard let index = configuration.plans.firstIndex(where: { $0.id == planID }) else { return }
            configuration.plans[index] = configuration.plans[index].with(correction: correction)
        }
    }

    /// The rule for an app on this plan, read from the configuration so an edit shows before the extension answers.
    func rule(for app: AppKey) -> AppRule? {
        guard let planID = snapshot?.planID else { return nil }
        return effectiveRule(for: app, in: configuration.rules[planID] ?? [:], leash: leash)
    }

    /// One save for every app given. Nil removes the rule, so the app is new again, or Always Allowed for a basic.
    func setState(_ state: AppState?, for apps: Set<AppKey>, plan planID: UUID) async {
        await update { $0.setState(state, for: apps, plan: planID) }
    }

    /// One save for every app given. Each keeps its state, and an app without a rule is allowed up to the limit.
    func setLimit(_ limit: Bytes?, for apps: Set<AppKey>, plan planID: UUID) async {
        await update { $0.setLimit(limit, for: apps, plan: planID) }
    }

    /// Today's extra data, for the whole plan or one app's own limit.
    func addTopUp(plan planID: UUID, app: AppKey? = nil) async {
        // The button stays on screen until the extension answers, so a second click on it in that time adds nothing.
        let target = TopUpTarget(plan: planID, app: app)
        guard addingData.insert(target).inserted else { return }
        defer { addingData.remove(target) }
        let day = CalendarDay(Date(), calendar: .leash)
        let bytes = AddDataAmount.current
        await update { $0.addTopUp(bytes, plan: planID, app: app, day: day) }
    }

    /// False when another plan has the network.
    func addNetwork(_ network: NetworkID, to planID: UUID) async -> Bool {
        var next = configuration
        guard reachable == true, snapshot?.network == network, next.addNetwork(network, to: planID) else {
            return false
        }
        var saved = false
        await apply(next) { saved = true }
        await refresh()
        return saved
    }

    func removePlan(_ planID: UUID) async {
        await update { $0.removePlan(planID) }
    }

    // The popover's edits go to the plan the Mac is on, and only while Leash responds.

    func setState(_ state: AppState?, for app: AppKey) async {
        guard let planID = currentPlanID else { return }
        await setState(state, for: [app], plan: planID)
    }

    func setLimit(_ limit: Bytes?, for app: AppKey) async {
        guard let planID = currentPlanID else { return }
        await setLimit(limit, for: [app], plan: planID)
    }

    func addTopUp(for app: AppKey? = nil) async {
        guard let planID = currentPlanID else { return }
        await addTopUp(plan: planID, app: app)
    }

    /// Nil resumes counting and blocking.
    func pause(_ pause: Pause?) async {
        await update { $0.pause = pause }
    }

    /// The plan the Mac is on, while Leash responds, so an edit meant for it can't land on a plan the Mac left.
    var currentPlanID: UUID? {
        reachable == true ? snapshot?.planID : nil
    }

    #if DEBUG
        /// Claude Code gets one key when the sandbox can read its signature and another when it can't.
        private static let allowedFromTheStart: [AppKey] = [
            .identifier("com.anthropic.claude-code"),
            .signed(team: "Q6L2SF6YDW", identifier: "com.anthropic.claude-code"),
        ]
    #endif

    private func update(_ change: (inout FilterConfiguration) -> Void) async {
        var next = configuration
        change(&next)
        await apply(next)
        await refresh()
    }

    /// Saves first. A send that fails is repeated by the next refresh.
    private func apply(_ next: FilterConfiguration, saved: () -> Void = {}) async {
        #if DEBUG
            if Demo.isOn {
                if Demo.savesFail {
                    saveProblem = "The sample disk is full."
                    return
                }
                configuration = next
                saved()
                return
            }
        #endif
        do {
            guard let file else { throw CocoaError(.fileNoSuchFile) }
            do {
                try file.save(next)
                saveProblem = nil
            } catch {
                saveProblem = error.localizedDescription
                throw error
            }
            configuration = next
            storeProblem = nil
            setAsideURL = nil
            saved()
            if connection.expectedBuild != nil {
                recheckConnection()
                // Scripted launches have no poller to deliver the saved edit.
                if scripted { await refresh() }
                if reachable == true, !client.needsResync {
                    say("configuration applied")
                } else {
                    say("configuration saved, waiting for the updated extension")
                }
                return
            }
            if try await send() { say("configuration applied") }
        } catch {
            client.invalidateWrites()
            say("configuration failed: \(error)")
        }
    }

    // MARK: Scripts

    func ping() async {
        do {
            guard let target = client.target else { throw FilterClient.ClientError.noService }
            let reply = try await client.ping()
            guard client.target == target, target.accepts(reply) else { throw FilterClient.ClientError.noService }
            say("ping: Leash Filter \(target.version)")
        } catch {
            say("ping failed: \(error)")
        }
    }

    func configure(json: String) async {
        do {
            await apply(try JSONDecoder.leash.decode(FilterConfiguration.self, from: Data(json.utf8)))
        } catch {
            say("configuration failed: \(error)")
        }
    }

    func printSnapshot() async {
        do {
            let json = try JSONEncoder.leash.encode(try await client.snapshot())
            say("snapshot \(String(decoding: json, as: UTF8.self))")
        } catch {
            say("snapshot failed: \(error)")
        }
    }

    /// The last `days` days on the plan the Mac is on, as JSON, or why there is none.
    func printHistory(days: Int) async {
        guard let remote = await historySnapshot() else {
            return say("history failed: \(HistoryFailure.unreachable)")
        }
        guard let planID = remote.planID else { return say("history wasn't read: no plan on this network") }
        guard let request = HistoryRequest.lastDays(days, planID: planID, now: Date(), calendar: .leash) else {
            return say("--history needs a number of days")
        }
        switch await history(request, from: remote) {
        case .success(let history):
            let json = (try? JSONEncoder.leash.encode(history)) ?? Data()
            say("history \(String(decoding: json, as: UTF8.self))")
        case .failure(let failure):
            say("history failed: \(failure)")
        }
    }

    // MARK: Helpers

    /// One NEFilterManager load and save at a time, so a refresh can't interleave with an enable or a disable.
    private func managed(_ operation: @escaping @MainActor () async -> Void) async {
        let previous = managerQueue
        let task = Task { @MainActor in
            await previous?.value
            await operation()
        }
        managerQueue = task
        await task.value
    }

    private func say(_ message: String) {
        lastMessage = message
        FileHandle.standardError.write(Data("leash: \(message)\n".utf8))
    }
}

/// A plan's extra data, or one app's on that plan.
private struct TopUpTarget: Hashable {
    let plan: UUID
    let app: AppKey?
}
