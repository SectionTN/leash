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
    private let configurationFile: ConfigurationFile?
    private let configurationSaveFailed = Atomic<Bool>(false)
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
    private var waiting: [FlowID: FlowOwner] = [:]
    /// Counts filter stops, so a flow bound while one runs isn't kept.
    private var stops = 0
    private var cuts: [AppKey: DropReason] = [:]
    /// The pause in force at the last plan choice, checked again every tick so a pause ends on time.
    private var pauseMode: Pause.Mode?
    private var digest = BlockedDigest()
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
        archive = UsageArchive(url: folder?.appendingPathComponent("usage.sqlite"))
        if archive.health == .failing { logger.error("usage store unavailable, counting in memory only") }
        configurationFile = folder.map { ConfigurationFile(url: $0.appendingPathComponent("configuration.json")) }
        loadConfiguration()
        let archive = archive
        let horizon = calendar.date(byAdding: .day, value: -UsageLedger.retentionDays, to: Date()) ?? .distantPast
        storage.async { archive.prune(before: horizon) }
    }

    func start(cut: @escaping @Sendable (NEFilterSocketFlow) -> Void, settingsChanged: @escaping @Sendable () -> Void) {
        locked {
            self.cut = cut
            self.settingsChanged = settingsChanged
            // A filter that starts again in this process waits for a fresh network report, as it did at launch.
            networkKnown = false
            choosePlan()
            guard timer == nil else { return }
            let timer = DispatchSource.makeTimerSource(queue: queue)
            timer.schedule(deadline: .now() + 1, repeating: 1)
            timer.setEventHandler { [weak self] in self?.tick(at: Date()) }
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
        let now = Date()
        let drained = meter.withMeter { $0.drain(at: now) }
        locked {
            if let planID = active?.plan.id {
                archive.record(Pause.counted(drained, under: pauseMode), planID: planID, at: now, calendar: calendar)
            }
            registry = FlowRegistry()
            waiting = [:]
            stops += 1
        }
        meter.withMeter { $0.forgetAllFlows() }
        archive.flush()
    }

    // MARK: Data provider

    func verdict(for app: AppKey) -> Verdict {
        locked {
            guard let active else { return .pass }
            let rule = effectiveRule(for: app, in: configuration.rules[active.plan.id] ?? [:])
            let usage = UsageContext(
                todayBytes: active.today.total.total,
                todayLimit: active.todayLimit(topUps: configuration.topUps, calendar: calendar),
                appTodayBytes: active.today.perApp[app]?.total ?? 0,
                appLimit: rule?.dailyLimit.map {
                    $0.saturatingAdd(
                        appTopUps(configuration.topUps, planID: active.plan.id, day: active.today.day)[app] ?? 0)
                })
            return decide(state: rule?.state, onPlan: true, blocking: pauseMode == nil, usage: usage)
        }
    }

    func watching(_ id: FlowID, owner: FlowOwner) {
        locked { waiting[id] = owner }
    }

    func blocked(_ app: AppKey) {
        locked { digest.noteBlocked(app, at: Date()) }
    }

    /// The flow's first outbound bytes named its connection. Nil key: the socket had no local port, so its packets go to Other.
    func bound(_ flow: NEFilterSocketFlow, id: FlowID, key: ConnectionKey?) {
        let now = Date()
        guard let (owner, stopsBefore) = locked({ waiting.removeValue(forKey: id).map { ($0, stops) } }) else { return }
        // An unidentified flow is never linked, so its packets stay under Other.
        if let key, case .app(let app) = owner { meter.withMeter { $0.link(key, flow: id, app: app, at: now) } }
        // A stop between those steps already forgot every flow, so this one is forgotten too.
        let registered = locked { () -> Bool in
            guard stops == stopsBefore else { return false }
            registry.register(flow, id: id, owner: owner)
            return true
        }
        if !registered { meter.withMeter { $0.forget(flow: id) } }
    }

    func flowTotals(_ id: FlowID, bytesIn: Bytes, bytesOut: Bytes) {
        meter.withMeter { $0.recordFlowTotals(flow: id, bytesIn: bytesIn, bytesOut: bytesOut) }
    }

    func closed(_ id: FlowID) {
        let now = Date()
        locked {
            waiting[id] = nil
            registry.remove(id: id)
        }
        meter.withMeter { $0.close(flow: id, at: now) }
    }

    // MARK: Packet provider and network

    func setPacketsRunning(_ running: Bool) {
        meter.withMeter { $0.packetsActive = running }
        locked { packetsRunning = running }
    }

    func networkChanged(_ state: NetworkState) {
        locked {
            network = state
            networkKnown = true
            choosePlan()
        }
    }

    // MARK: App

    func apply(_ configuration: FilterConfiguration) {
        let now = Date()
        let drained = meter.withMeter { $0.drain(at: now) }
        let reapply = locked { () -> (@Sendable () -> Void)? in
            // Counted before the change, so a pause that starts or ends here splits the bytes at this moment.
            account(drained, at: now)
            let old = self.configuration
            for (planID, rules) in configuration.rules {
                for (app, rule) in rules where old.rules[planID]?[app]?.state != rule.state { digest.forget(app) }
            }
            // Queued under the lock, so two applies save in the order they were installed.
            save(configuration)
            return install(configuration) ? settingsChanged : nil
        }
        reapply?()
    }

    func snapshot() -> FilterSnapshot {
        let failing = archive.health == .failing || configurationSaveFailed.load(ordering: .relaxed)
        return locked {
            let rules = active.flatMap { configuration.rules[$0.plan.id] } ?? [:]
            let perApp = active?.today.perApp ?? [:]
            let apps = Set(perApp.keys).union(rules.keys).map { app in
                AppSnapshot(
                    app: app, today: perApp[app] ?? .zero, rule: effectiveRule(for: app, in: rules), cut: cuts[app])
            }
            return FilterSnapshot(
                configured: configured, network: network.network, planID: active?.plan.id,
                counting: active == nil || pauseMode == .full ? .off : packetsRunning ? .packets : .statistics,
                todayTotal: active?.today.total ?? .zero,
                todayLimit: active?.todayLimit(topUps: configuration.topUps, calendar: calendar), apps: apps,
                blockedAttempts: digest.lastAttempts, period: active?.periodSnapshot(calendar: calendar),
                checkingNetwork: network.interfaceIndex != nil && network.network == nil,
                isExpensive: network.isExpensive, storage: failing ? .failing : .saved)
        }
    }

    // MARK: Tick

    private func tick(at now: Date) {
        let drained = meter.withMeter { $0.drain(at: now) }
        let (flows, unidentified, cut) = locked {
            () -> ([NEFilterSocketFlow], Int, (@Sendable (NEFilterSocketFlow) -> Void)?) in
            // These bytes came under the mode before this tick, so a full pause that just ended still drops them.
            account(drained, at: now)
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
                    todayLimit: day.todayLimit(topUps: configuration.topUps, calendar: calendar))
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
        let chosen = network.network.flatMap { id in configuration.plans.first { $0.covers(id) } }
        if chosen != active?.plan {
            active = chosen.map { load($0, at: Date(), current: active) }
        }
        pauseMode = configuration.activePause(at: Date())?.mode
        // A paused plan still watches its flows, so the first tick after the pause can cut them.
        onPlan.store(active != nil, ordering: .relaxed)
        blocking.store(pauseMode == nil, ordering: .relaxed)
        let unidentified = network.network == nil && network.interfaceIndex != nil
        undecided.store(active == nil && (!configured || !networkKnown || unidentified), ordering: .relaxed)
        let counting = active != nil && pauseMode != .full
        planInterface.store(counting ? network.interfaceIndex ?? 0 : 0, ordering: .relaxed)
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
