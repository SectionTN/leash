import Foundation
import LeashCore
import NetworkExtension
import Synchronization
import os

private let logger = Logger(subsystem: "me.sectiontn.leash", category: "storage")
private let flowLogger = Logger(subsystem: "me.sectiontn.leash", category: "flows")

/// What both providers share in the extension process: rules, the meter, kept flows and today's usage.
final class Engine: @unchecked Sendable {
    static let shared = Engine()
    /// A crash loses at most this many seconds of counts.
    private static let flushInterval: TimeInterval = 5
    /// The wait after a failed store read, so a damaged file isn't read under the lock every second.
    private static let readRetryInterval: TimeInterval = 30

    let meter = SharedMeter()
    /// The interface the packet provider counts on, 0 when the Mac isn't on a plan network.
    let planInterface = Atomic<UInt32>(0)
    let countLocal = Atomic<Bool>(false)
    let onPlan = Atomic<Bool>(false)
    /// True until there is a configuration and a first network report, and while a network isn't identified yet.
    let undecided = Atomic<Bool>(true)
    /// False during any pause, so flows are watched and none is dropped.
    let blocking = Atomic<Bool>(true)

    private let lock = NSLock()
    /// Read on every use, so a time zone change moves midnight with it.
    private var calendar: Calendar { .leash }
    private let queue = DispatchQueue(label: "me.sectiontn.leash.engine")
    /// Disk writes run here, never under the lock.
    private let storage = DispatchQueue(label: "me.sectiontn.leash.storage")
    private let archive: UsageArchive
    /// Its own query-only connection to the archive's file, so a history request never waits on the archive or the lock.
    private let reader: UsageReader
    private let configurationFile: ConfigurationFile?
    private let configurationSaveFailed = Atomic<Bool>(false)
    /// Leash itself, as signed by this extension's team. Its traffic is never cut.
    private let leash = LeashItself.key(team: CodeSigning.ownTeamIdentifier())
    private var timer: DispatchSourceTimer?
    private var flushTimer: DispatchSourceTimer?
    private var configuration = FilterConfiguration.empty
    private var configured = false
    private var network = NetworkState.none
    private var networkKnown = false
    private var active: PlanDay?
    /// Set after a failed store read: `active` is an estimate until a read at this time works.
    private var retryReadAt: Date?
    private var packetsRunning = false
    private var registry = FlowRegistry<NEFilterSocketFlow>()
    /// Counts filter stops, so a flow bound while one runs isn't kept.
    private var stops = 0
    private var cuts: [AppKey: DropReason] = [:]
    /// The pause in force at the last plan choice, checked again every tick so a pause ends on time.
    private var pauseMode: Pause.Mode?
    private var blocks = PlanBlocks()
    private var cut: (@Sendable (NEFilterSocketFlow) -> Void)?
    private var settingsChanged: (@Sendable () -> Void)?

    /// Opens the usage store and the last configuration, so a restarted extension enforces without the app.
    private init() {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Leash", isDirectory: true)
        if let folder {
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            } catch {
                logger.error("can't create the storage folder: \(String(describing: error), privacy: .public)")
            }
        }
        let store = folder?.appendingPathComponent("usage.sqlite")
        archive = UsageArchive(url: store)
        reader = UsageReader(url: store)
        if archive.health == .failing { logger.error("usage store unavailable, counting in memory only") }
        configurationFile = folder.map { ConfigurationFile(url: $0.appendingPathComponent("configuration.json")) }
        loadConfiguration()
        let archive = archive
        let horizon = calendar.date(byAdding: .day, value: -UsageLedger.retentionDays, to: Date()) ?? .distantPast
        storage.async { archive.prune(before: horizon) }
    }

    func start(cut: @escaping @Sendable (NEFilterSocketFlow) -> Void, settingsChanged: @escaping @Sendable () -> Void) {
        accounting { _ in
            self.cut = cut
            self.settingsChanged = settingsChanged
            // A filter that starts again in this process waits for a fresh network report, as it did at launch.
            networkKnown = false
            choosePlan()
            guard timer == nil else { return }
            let timer = DispatchSource.makeTimerSource(queue: queue)
            timer.schedule(deadline: .now() + 1, repeating: 1)
            timer.setEventHandler { [weak self] in self?.tick() }
            timer.resume()
            self.timer = timer
            let flushTimer = DispatchSource.makeTimerSource(queue: storage)
            flushTimer.schedule(deadline: .now() + Self.flushInterval, repeating: Self.flushInterval)
            flushTimer.setEventHandler { [archive] in archive.flush() }
            flushTimer.resume()
            self.flushTimer = flushTimer
        }
    }

    /// A stopped filter can't cut its flows or hear them close. Their sockets can outlive it, so their apps stay linked.
    func stop() {
        accounting { _ in
            registry = FlowRegistry()
            cuts = [:]
            stops += 1
        }
        meter.withMeter { $0.forgetAllFlows() }
        archive.flush()
    }

    // MARK: Data provider

    func verdict(for app: AppKey) -> Verdict {
        locked {
            guard let active else { return .pass }
            let rule = effectiveRule(for: app, in: configuration.rules[active.plan.id] ?? [:], leash: leash)
            let usage = UsageContext(
                todayBytes: active.today.total.total,
                todayLimit: active.todayLimit(topUps: configuration.topUps, calendar: calendar),
                appTodayBytes: active.today.perApp[app]?.total ?? 0,
                appLimit: rule?.dailyLimit.map {
                    $0.saturatingAdd(
                        appTopUps(configuration.topUps, planID: active.plan.id, day: active.today.day)[app] ?? 0)
                })
            let verdict = decide(
                state: rule?.state, onPlan: true, blocking: pauseMode == nil,
                newApps: active.plan.newApps ?? configuration.newApps,
                usage: usage)
            if case .drop = verdict { blocks.noteBlocked(app, on: active.plan.id, at: Date()) }
            return verdict
        }
    }

    /// A server can send without waiting for an outbound byte, so keep the flow from the start.
    func watching(_ flow: NEFilterSocketFlow, owner: FlowOwner) {
        locked {
            registry.register(flow, id: flow.identifier, owner: owner)
            if case .app(let app) = owner {
                meter.withMeter { $0.opened(flow: flow.identifier, app: app) }
            }
        }
    }

    /// An unidentified flow or a socket with no local port stays under Other.
    func bound(id: FlowID, key: ConnectionKey?) {
        guard let key, let (app, stopsBefore) = locked({ registry.app(for: id).map { ($0, stops) } }) else { return }
        meter.withMeter { $0.link(key, flow: id, app: app, at: Date()) }
        if locked({ stops != stopsBefore }) { meter.withMeter { $0.forget(flow: id) } }
    }

    func flowTotals(_ id: FlowID, bytesIn: Bytes, bytesOut: Bytes) {
        meter.withMeter { $0.recordFlowTotals(flow: id, bytesIn: bytesIn, bytesOut: bytesOut) }
    }

    func closed(_ id: FlowID, final: UsageTotals) {
        let now = Date()
        _ = locked { registry.remove(id: id) }
        meter.withMeter { $0.close(flow: id, at: now, final: final) }
    }

    // MARK: Packet provider and network

    func setPacketsRunning(_ running: Bool) {
        meter.withMeter { $0.packetsActive = running }
        locked { packetsRunning = running }
    }

    func networkChanged(_ state: NetworkState) {
        accounting { _ in
            network = state
            networkKnown = true
            choosePlan()
        }
    }

    // MARK: App

    func apply(_ configuration: FilterConfiguration) {
        let reapply = accounting { _ -> (@Sendable () -> Void)? in
            blocks.reconfigure(from: self.configuration, to: configuration)
            cuts = [:]
            // Queued under the lock, so two applies save in the order they were installed.
            save(configuration)
            return install(configuration) ? settingsChanged : nil
        }
        reapply?()
    }

    func snapshot() -> FilterSnapshot {
        locked {
            let failing = archive.health == .failing || configurationSaveFailed.load(ordering: .relaxed)
            let rules = active.flatMap { configuration.rules[$0.plan.id] } ?? [:]
            let perApp = active?.today.perApp ?? [:]
            let apps = Set(perApp.keys).union(rules.keys).map { app in
                AppSnapshot(
                    app: app, today: perApp[app] ?? .zero, rule: effectiveRule(for: app, in: rules, leash: leash),
                    cut: cuts[app])
            }
            return FilterSnapshot(
                configured: configured, network: network.network, planID: active?.plan.id,
                counting: active == nil || pauseMode == .full ? .off : packetsRunning ? .packets : .statistics,
                todayTotal: active?.today.total ?? .zero,
                todayLimit: active?.todayLimit(topUps: configuration.topUps, calendar: calendar), apps: apps,
                blockedAttempts: blocks.attempts(on: active?.plan.id),
                period: active?.periodSnapshot(calendar: calendar),
                checkingNetwork: network.interfaceIndex != nil && network.network == nil,
                isExpensive: network.isExpensive, storage: failing ? .failing : .saved,
                historyStatus: archive.historyStatus,
                serviceVersion: FilterSnapshot.currentServiceVersion)
        }
    }

    /// Saved usage as last flushed, for the app's History. It takes neither the lock nor the archive.
    func history(_ request: HistoryRequest) throws -> UsageHistory {
        try reader.history(request)
    }

    // MARK: Tick

    private func tick() {
        let (flows, unidentified, cut) = accounting {
            now -> ([NEFilterSocketFlow], Int, (@Sendable (NEFilterSocketFlow) -> Void)?) in
            if configuration.activePause(at: now)?.mode != pauseMode { choosePlan() }
            // Flows kept without an app are cut once blocking is on, and forgotten on a network off every plan.
            var flows = registry.applyUnidentified(
                decideKeptUnidentified(
                    onPlan: active != nil, undecided: undecided.load(ordering: .relaxed),
                    networkNamed: network.network != nil, blocking: pauseMode == nil))
            let unidentified = flows.count
            guard let day = active else { return (flows, unidentified, self.cut) }
            cuts =
                pauseMode != nil
                ? [:]
                : appsToCut(
                    rules: configuration.rules[day.plan.id] ?? [:], appToday: day.today.perApp.mapValues(\.total),
                    appsWithFlows: registry.appsWithUncutFlows,
                    appTopUps: appTopUps(configuration.topUps, planID: day.plan.id, day: day.today.day),
                    todayBytes: day.today.total.total,
                    todayLimit: day.todayLimit(topUps: configuration.topUps, calendar: calendar),
                    newApps: day.plan.newApps ?? configuration.newApps, leash: leash)
            flows += cuts.keys.flatMap { registry.takeUncut(for: $0) }
            return (flows, unidentified, self.cut)
        }
        if unidentified > 0 {
            flowLogger.notice("cut \(unidentified, privacy: .public) kept flows, their app is unknown")
        }
        for flow in flows { cut?(flow) }
    }

    // MARK: Storage

    /// A missing file starts unconfigured. An unreadable one is moved aside first.
    private func loadConfiguration() {
        guard let configurationFile, FileManager.default.fileExists(atPath: configurationFile.url.path) else { return }
        do {
            _ = install(try configurationFile.load())
        } catch {
            let aside = try? configurationFile.setAside()
            logger.error(
                "saved configuration unreadable, moved to \(aside?.lastPathComponent ?? "nowhere", privacy: .public)")
        }
    }

    private func save(_ configuration: FilterConfiguration) {
        guard let configurationFile else {
            configurationSaveFailed.store(true, ordering: .relaxed)
            return
        }
        storage.async { [self] in
            do {
                try configurationFile.save(configuration)
                configurationSaveFailed.store(false, ordering: .relaxed)
            } catch {
                configurationSaveFailed.store(true, ordering: .relaxed)
                logger.error("can't save the configuration: \(String(describing: error), privacy: .public)")
            }
        }
    }

    // MARK: Locked helpers

    /// Drain under the previous plan and pause before installing a change.
    private func accounting<Result>(_ change: (Date) -> Result) -> Result {
        meter.withDrain { drained, now in
            locked {
                account(drained, at: now)
                return change(now)
            }
        }
    }

    /// Adds drained bytes to the plan's day and the store. It runs before the pause or the plan they were used under changes.
    private func account(_ drained: [AppKey: UsageTotals], at now: Date) {
        guard var day = active else { return }
        let counted = Pause.counted(drained, under: pauseMode)
        archive.record(counted, planID: day.plan.id, at: now, calendar: calendar)
        let newDay = !day.holds(now, calendar: calendar)
        if newDay || retryReadAt.map({ now >= $0 }) == true {
            day = load(day.plan, at: now, current: day, drained: counted)
        } else {
            day.add(counted, at: now, calendar: calendar)
        }
        active = day
        guard newDay else { return }
        cuts = [:]
        let archive = archive
        let horizon = calendar.date(byAdding: .day, value: -UsageLedger.retentionDays, to: now) ?? .distantPast
        storage.async { archive.prune(before: horizon) }
    }

    /// Returns true when the local traffic switch changed, so the provider's settings need applying again.
    private func install(_ configuration: FilterConfiguration) -> Bool {
        self.configuration = configuration
        configured = true
        choosePlan()
        #if DEBUG
            let local = configuration.countLocalTraffic
        #else
            let local = false
        #endif
        return countLocal.exchange(local, ordering: .relaxed) != local
    }

    /// Reads the store only when the plan or its settings change.
    private func choosePlan() {
        let now = Date()
        let chosen = network.network.flatMap { id in configuration.plans.first { $0.covers(id) } }
        let mode = configuration.activePause(at: now)?.mode
        let nextInterface = chosen != nil && mode != .full ? network.interfaceIndex ?? 0 : 0
        if chosen?.id != active?.plan.id || nextInterface != planInterface.load(ordering: .relaxed)
            || (mode == .full) != (pauseMode == .full)
        {
            // Switch interfaces between packets, before loading the next plan's figures.
            let remaining = meter.withMeter { meter in
                planInterface.store(nextInterface, ordering: .relaxed)
                return meter.drain(at: now, includingUnlinked: true)
            }
            if !remaining.isEmpty { account(remaining, at: now) }
        }
        if chosen != active?.plan {
            cuts = [:]
            active = chosen.map { load($0, at: now, current: active) }
        }
        pauseMode = mode
        // A paused plan still watches its flows, so the first tick after the pause can cut them.
        onPlan.store(active != nil, ordering: .relaxed)
        blocking.store(pauseMode == nil, ordering: .relaxed)
        let unidentified = network.network == nil && network.interfaceIndex != nil
        undecided.store(active == nil && (!configured || !networkKnown || unidentified), ordering: .relaxed)
    }

    /// The store's figures, or an estimate from memory while the store can't be read. `drained` is already in the archive.
    private func load(
        _ plan: Plan, at now: Date, current: PlanDay?, drained: [AppKey: UsageTotals] = [:]
    ) -> PlanDay {
        do {
            let loaded = try archive.planDay(for: plan, at: now, calendar: calendar)
            retryReadAt = nil
            return loaded
        } catch {
            if retryReadAt == nil { logger.error("can't read usage: \(String(describing: error), privacy: .public)") }
            retryReadAt = now.addingTimeInterval(Self.readRetryInterval)
            return PlanDay.estimate(for: plan, from: current, at: now, adding: drained, calendar: calendar)
        }
    }

    private func locked<Result>(_ body: () -> Result) -> Result {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }
}
