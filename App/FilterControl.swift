import AppKit
import LeashCore
import NetworkExtension
import SystemExtensions

/// Installs the system extension, turns the filter on and off, and keeps the extension's configuration in step.
@MainActor @Observable
final class FilterControl: NSObject, OSSystemExtensionRequestDelegate {
    var status = "Idle"
    private(set) var snapshot: FilterSnapshot?
    private(set) var configuration: FilterConfiguration
    private(set) var filterEnabled = false
    /// Set when the saved configuration couldn't be read. The extension keeps its plan until the user edits one.
    private(set) var storeProblem: String?
    let client = FilterClient()
    /// dev.sh launches the app with arguments. Then only those run, so the window can't undo a timed revert.
    let scripted = CommandLine.arguments.dropFirst().contains { $0.hasPrefix("--") }
    private let file: ConfigurationFile?
    @ObservationIgnored private var pending: CheckedContinuation<Void, Never>?
    @ObservationIgnored private var managerQueue: Task<Void, Never>?
    @ObservationIgnored private var packetFiltering: Bool?
    /// A packet switch that failed is tried again only when the wanted state or the filter changes.
    @ObservationIgnored private var failedPacketSwitch: Bool?
    @ObservationIgnored private var filterObserver: (any NSObjectProtocol)?

    /// An unreadable store is moved aside, or kept and never saved over when it can't be moved.
    override init() {
        var file = ConfigurationFile.app
        var problem: String?
        do {
            configuration = try file?.load() ?? .empty
        } catch {
            configuration = .empty
            if let aside = try? file?.setAside() {
                problem = "Leash couldn't read its saved settings and moved them to \(aside.lastPathComponent)."
            } else {
                problem =
                    "Leash couldn't read its saved settings and won't save over them. Move or delete \(file?.url.path ?? "the file")."
                file = nil
            }
        }
        self.file = file
        storeProblem = problem
        super.init()
        if let problem { say(problem) }
    }

    /// Runs the arguments scripts/dev.sh passes, in order, and quits after --quit.
    func runArguments(_ arguments: [String]) async {
        var remaining = arguments.dropFirst().makeIterator()
        while let argument = remaining.next() {
            switch argument {
            case "--activate": await activate()
            case "--deactivate":
                await submit(.deactivationRequest(forExtensionWithIdentifier: LeashIDs.filterBundleID, queue: .main))
            case "--enable": await setEnabled(true)
            case "--disable": await setEnabled(false)
            case "--ping": await ping()
            case "--packets": await setPacketFiltering(remaining.next() == "on")
            case "--configure-json": await configure(json: remaining.next() ?? "")
            case "--snapshot": await printSnapshot()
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

    func activate() async {
        await submit(.activationRequest(forExtensionWithIdentifier: LeashIDs.filterBundleID, queue: .main))
    }

    /// Keeps the saved provider configuration, so turning the filter on doesn't reset packet filtering.
    func setEnabled(_ enabled: Bool) async {
        await managed {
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
                self.filterEnabled = enabled
                self.packetFiltering = manager.providerConfiguration?.filterPackets
                self.failedPacketSwitch = nil
                self.say(enabled ? "filter enabled" : "filter disabled")
            } catch {
                self.say("filter \(enabled ? "enable" : "disable") failed: \(error)")
            }
        }
    }

    /// Saves `filterPackets` only when it changes, so joining the same network twice costs nothing.
    func setPacketFiltering(_ on: Bool) async {
        await managed {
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

    func loadState() async {
        await managed {
            let manager = NEFilterManager.shared()
            try? await manager.loadFromPreferences()
            self.filterEnabled = manager.isEnabled
            self.packetFiltering = manager.providerConfiguration?.filterPackets
        }
    }

    /// Follows filter changes made outside this window, such as the switch in System Settings.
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
        do {
            if client.needsResync, storeProblem == nil { try await send() }
            var snapshot = try await client.snapshot()
            // An extension with no configuration has nothing to lose, even to an empty one.
            if !snapshot.configured {
                try await send()
                snapshot = try await client.snapshot()
            }
            self.snapshot = snapshot
            let wanted = snapshot.planID != nil
            if filterEnabled, packetFiltering != wanted, failedPacketSwitch != wanted {
                await setPacketFiltering(wanted)
            }
        } catch {
            snapshot = nil
        }
    }

    private func send() async throws {
        try await client.setConfiguration(configuration)
        client.needsResync = false
    }

    // MARK: Plan and rules

    /// Apple's basics start Essential. Debug builds also allow this app and Claude Code, so development keeps working.
    func markPlan(
        _ network: NetworkID, name: String, size: Bytes, periodDays: Int, startDay: CalendarDay, usedSoFar: Bytes? = nil
    ) async {
        guard !configuration.plans.contains(where: { $0.covers(network) }) else {
            return say("this network already has a plan")
        }
        let plan = Plan(name: name, size: size, periodDays: periodDays, startDay: startDay, networks: [network])
        var rules: [AppKey: AppRule] = [:]
        for app in AppleBasics.essentials { rules[app] = AppRule(state: .essential) }
        #if DEBUG
            for app in Self.allowedFromTheStart { rules[app] = AppRule(state: .allowed) }
        #endif
        await update {
            $0.plans.append(plan)
            $0.rules[plan.id] = rules
        }
        if let usedSoFar { await setUsedSoFar(usedSoFar, planID: plan.id) }
    }

    /// Keeps the plan's id and correction, so the usage already counted for it still applies.
    func editPlan(
        _ plan: Plan, name: String, size: Bytes, periodDays: Int, startDay: CalendarDay, usedSoFar: Bytes? = nil
    ) async {
        await update { configuration in
            guard let index = configuration.plans.firstIndex(where: { $0.id == plan.id }) else { return }
            let current = configuration.plans[index]
            configuration.plans[index] = Plan(
                id: current.id, name: name, size: size, periodDays: periodDays, startDay: startDay,
                networks: current.networks, correction: current.correction)
        }
        if let usedSoFar { await setUsedSoFar(usedSoFar, planID: plan.id) }
    }

    /// Makes the period's total, today included, read `used`. Only the plan this Mac is on has a count to correct.
    func setUsedSoFar(_ used: Bytes, planID: UUID) async {
        guard let snapshot else { return say("used so far wasn't set: Leash can't reach its extension") }
        guard snapshot.planID == planID, let period = snapshot.period else {
            return say("used so far wasn't set: this Mac isn't on that plan's network")
        }
        let correction = UsageCorrection.reaching(used, period: period, todayTotal: snapshot.todayTotal.total)
        await update { configuration in
            guard let index = configuration.plans.firstIndex(where: { $0.id == planID }) else { return }
            let plan = configuration.plans[index]
            configuration.plans[index] = Plan(
                id: plan.id, name: plan.name, size: plan.size, periodDays: plan.periodDays, startDay: plan.startDay,
                networks: plan.networks, correction: correction)
        }
    }

    /// The rule for an app on this plan, read from the configuration so an edit shows before the extension answers.
    func rule(for app: AppKey) -> AppRule? {
        guard let planID = snapshot?.planID else { return nil }
        return effectiveRule(for: app, in: configuration.rules[planID] ?? [:])
    }

    /// Keeps the app's limit. Nil removes the rule and its limit, so the app is unknown, or Essential for a basic.
    func setState(_ state: AppState?, for app: AppKey) async {
        guard let planID = snapshot?.planID else { return }
        await update { configuration in
            let limit = configuration.rules[planID]?[app]?.dailyLimit
            configuration.rules[planID, default: [:]][app] = state.map { AppRule(state: $0, dailyLimit: limit) }
        }
    }

    /// Keeps the app's state. A limit on an app without a rule allows it up to that limit.
    func setLimit(_ limit: Bytes?, for app: AppKey) async {
        guard let planID = snapshot?.planID else { return }
        await update { configuration in
            let state = effectiveRule(for: app, in: configuration.rules[planID] ?? [:])?.state ?? .allowed
            configuration.rules[planID, default: [:]][app] = AppRule(state: state, dailyLimit: limit)
        }
    }

    func addTopUp() async {
        guard let planID = snapshot?.planID else { return }
        let day = CalendarDay(Date(), calendar: .current)
        await update { $0.topUps.append(TopUp(planID: planID, day: day, app: nil, bytes: .defaultTopUp)) }
    }

    func removePlan() async {
        guard let planID = snapshot?.planID else { return }
        await update { configuration in
            configuration.plans.removeAll { $0.id == planID }
            configuration.rules[planID] = nil
            configuration.topUps.removeAll { $0.planID == planID }
        }
    }

    #if DEBUG
        /// Claude Code gets one key when the sandbox can read its signature and another when it can't.
        private static var allowedFromTheStart: [AppKey] {
            var apps: [AppKey] = [
                .identifier("com.anthropic.claude-code"),
                .signed(team: "Q6L2SF6YDW", identifier: "com.anthropic.claude-code"),
            ]
            if let team = CodeSigning.ownTeamIdentifier() {
                apps.append(.signed(team: team, identifier: LeashIDs.appBundleID))
            }
            return apps
        }
    #endif

    private func update(_ change: (inout FilterConfiguration) -> Void) async {
        var next = configuration
        change(&next)
        await apply(next)
        await refresh()
    }

    /// Saves first. A send that fails is repeated by the next refresh.
    private func apply(_ next: FilterConfiguration) async {
        do {
            guard let file else { throw CocoaError(.fileNoSuchFile) }
            try file.save(next)
            configuration = next
            storeProblem = nil
            try await send()
            say("configuration applied")
        } catch {
            client.needsResync = true
            say("configuration failed: \(error)")
        }
    }

    // MARK: Scripts

    func ping() async {
        do {
            say("ping: \(try await client.ping())")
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

    /// One request at a time, so a second click can't leave the first one waiting forever.
    private func submit(_ request: OSSystemExtensionRequest) async {
        guard pending == nil else { return say("a request is already running") }
        await withCheckedContinuation { continuation in
            pending = continuation
            request.delegate = self
            OSSystemExtensionManager.shared.submitRequest(request)
            say("submitted \(request.identifier)")
        }
    }

    private func finish(_ message: String) {
        say(message)
        pending?.resume()
        pending = nil
    }

    private func say(_ message: String) {
        status = message
        FileHandle.standardError.write(Data("leash: \(message)\n".utf8))
    }

    nonisolated func request(
        _ request: OSSystemExtensionRequest, actionForReplacingExtension existing: OSSystemExtensionProperties,
        withExtension ext: OSSystemExtensionProperties
    ) -> OSSystemExtensionRequest.ReplacementAction {
        let (old, new) = (existing.bundleVersion, ext.bundleVersion)
        MainActor.assumeIsolated { say("replacing build \(old) with \(new)") }
        return .replace
    }

    nonisolated func requestNeedsUserApproval(_ request: OSSystemExtensionRequest) {
        MainActor.assumeIsolated {
            say("needs approval in System Settings > General > Login Items & Extensions > Network Extensions")
        }
    }

    nonisolated func request(
        _ request: OSSystemExtensionRequest, didFinishWithResult result: OSSystemExtensionRequest.Result
    ) {
        MainActor.assumeIsolated {
            finish(result == .completed ? "request completed" : "request completes after reboot")
        }
    }

    nonisolated func request(_ request: OSSystemExtensionRequest, didFailWithError error: any Error) {
        MainActor.assumeIsolated { finish("request failed: \(error)") }
    }
}
