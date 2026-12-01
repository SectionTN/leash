import Foundation
import LeashCore
import NetworkExtension
import Synchronization

/// What both providers share in the extension process: rules, the meter, kept flows and today's usage.
final class Engine: @unchecked Sendable {
    static let shared = Engine()

    let meter = SharedMeter()
    /// The interface the packet provider counts on, 0 when the Mac isn't on a plan network.
    let planInterface = Atomic<UInt32>(0)
    let countLocal = Atomic<Bool>(false)
    let onPlan = Atomic<Bool>(false)
    /// True until the app sent a configuration, and while an interface is up but its network isn't identified yet.
    let undecided = Atomic<Bool>(true)

    private let lock = NSLock()
    private let calendar = Calendar.autoupdatingCurrent
    private let queue = DispatchQueue(label: "me.sectiontn.leash.engine")
    private var timer: DispatchSourceTimer?
    private var configuration = FilterConfiguration.empty
    private var configured = false
    private var network = NetworkState.none
    private var plan: Plan?
    private var packetsRunning = false
    private var registry = FlowRegistry<NEFilterSocketFlow>()
    private var waiting: [FlowID: AppKey] = [:]
    /// Counts filter stops, so a flow bound while one runs isn't kept.
    private var stops = 0
    private var ledger = UsageLedger()
    private var today = TodayUsage(day: CalendarDay(Date(), calendar: .autoupdatingCurrent))
    private var usedBeforeToday: Bytes = 0
    private var cuts: [AppKey: DropReason] = [:]
    private var digest = BlockedDigest()
    private var cut: (@Sendable (NEFilterSocketFlow) -> Void)?
    private var settingsChanged: (@Sendable () -> Void)?

    func start(cut: @escaping @Sendable (NEFilterSocketFlow) -> Void, settingsChanged: @escaping @Sendable () -> Void) {
        locked {
            self.cut = cut
            self.settingsChanged = settingsChanged
            guard timer == nil else { return }
            let timer = DispatchSource.makeTimerSource(queue: queue)
            timer.schedule(deadline: .now() + 1, repeating: 1)
            timer.setEventHandler { [weak self] in self?.tick(at: Date()) }
            timer.resume()
            self.timer = timer
        }
    }

    /// A stopped filter can't cut its flows or hear them close. Their sockets can outlive it, so their apps stay linked.
    func stop() {
        locked {
            registry = FlowRegistry()
            waiting = [:]
            stops += 1
        }
        meter.withMeter { $0.forgetAllFlows() }
    }

    // MARK: Data provider

    func verdict(for app: AppKey) -> Verdict {
        locked {
            guard let plan else { return .pass }
            let rule = effectiveRule(for: app, in: configuration.rules[plan.id] ?? [:])
            let usage = UsageContext(
                todayBytes: today.total.total, todayLimit: todayLimit(plan),
                appTodayBytes: today.perApp[app]?.total ?? 0,
                appLimit: rule?.dailyLimit.map {
                    $0.saturatingAdd(appTopUps(configuration.topUps, planID: plan.id, day: today.day)[app] ?? 0)
                })
            return decide(state: rule?.state, onPlan: true, usage: usage)
        }
    }

    func watching(_ id: FlowID, app: AppKey) {
        locked { waiting[id] = app }
    }

    func blocked(_ app: AppKey) {
        locked { digest.noteBlocked(app, at: Date()) }
    }

    /// The flow's first outbound bytes named its connection. Nil key: the socket had no local port, so its packets go to Other.
    func bound(_ flow: NEFilterSocketFlow, id: FlowID, key: ConnectionKey?) {
        let now = Date()
        guard let (app, stopsBefore) = locked({ waiting.removeValue(forKey: id).map { ($0, stops) } }) else { return }
        if let key { meter.withMeter { $0.link(key, flow: id, app: app, at: now) } }
        // A stop between those steps already forgot every flow, so this one is forgotten too.
        let registered = locked { () -> Bool in
            guard stops == stopsBefore else { return false }
            registry.register(flow, id: id, app: app)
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
            choosePlan()
        }
    }

    // MARK: App

    func apply(_ configuration: FilterConfiguration) {
        let reapply = locked { () -> (@Sendable () -> Void)? in
            let old = self.configuration
            for (planID, rules) in configuration.rules {
                for (app, rule) in rules where old.rules[planID]?[app]?.state != rule.state { digest.forget(app) }
            }
            self.configuration = configuration
            configured = true
            choosePlan()
            #if DEBUG
                let local = configuration.countLocalTraffic
            #else
                let local = false
            #endif
            let changed = countLocal.exchange(local, ordering: .relaxed) != local
            return changed ? settingsChanged : nil
        }
        reapply?()
    }

    func snapshot() -> FilterSnapshot {
        locked {
            let rules = plan.flatMap { configuration.rules[$0.id] } ?? [:]
            let apps = Set(today.perApp.keys).union(rules.keys).map { app in
                AppSnapshot(
                    app: app, today: today.perApp[app] ?? .zero, rule: effectiveRule(for: app, in: rules),
                    cut: cuts[app])
            }
            return FilterSnapshot(
                configured: configured, network: network.network, planID: plan?.id,
                counting: plan == nil ? .off : packetsRunning ? .packets : .statistics,
                todayTotal: today.total, todayLimit: plan.map(todayLimit), apps: apps,
                blockedAttempts: digest.lastAttempts)
        }
    }

    // MARK: Tick

    private func tick(at now: Date) {
        let drained = meter.withMeter { $0.drain(at: now) }
        let (flows, cut) = locked { () -> ([NEFilterSocketFlow], (@Sendable (NEFilterSocketFlow) -> Void)?) in
            guard let plan else { return ([], nil) }
            let day = CalendarDay(now, calendar: calendar)
            if day != today.day { resetToday(plan, at: now) }
            for (app, bytes) in drained {
                ledger.record(
                    app: app, planID: plan.id, bytesIn: bytes.bytesIn, bytesOut: bytes.bytesOut, at: now,
                    calendar: calendar)
            }
            today.add(drained, at: now, calendar: calendar)
            cuts = appsToCut(
                rules: configuration.rules[plan.id] ?? [:], appToday: today.perApp.mapValues(\.total),
                appsWithFlows: registry.appsWithUncutFlows,
                appTopUps: appTopUps(configuration.topUps, planID: plan.id, day: today.day),
                todayBytes: today.total.total, todayLimit: todayLimit(plan))
            return (cuts.keys.flatMap { registry.takeUncut(for: $0) }, self.cut)
        }
        for flow in flows { cut?(flow) }
    }

    // MARK: Locked helpers

    private func choosePlan() {
        let chosen = network.network.flatMap { id in configuration.plans.first { $0.covers(id) } }
        if chosen?.id != plan?.id || chosen != plan {
            plan = chosen
            if let chosen { resetToday(chosen, at: Date()) }
        }
        onPlan.store(plan != nil, ordering: .relaxed)
        let unidentified = network.network == nil && network.interfaceIndex != nil
        undecided.store(plan == nil && (!configured || unidentified), ordering: .relaxed)
        planInterface.store(plan != nil ? network.interfaceIndex ?? 0 : 0, ordering: .relaxed)
    }

    private func resetToday(_ plan: Plan, at now: Date) {
        let day = CalendarDay(now, calendar: calendar)
        let dayStart = day.start(in: calendar)
        let period = plan.period(containing: now, calendar: calendar)
        usedBeforeToday = ledger.totals(planID: plan.id, from: period.start, to: dayStart).total
        let perApp = ledger.ranking(planID: plan.id, from: dayStart, to: .distantFuture)
        today = TodayUsage(day: day, perApp: Dictionary(uniqueKeysWithValues: perApp.map { ($0.app, $0.totals) }))
    }

    private func todayLimit(_ plan: Plan) -> Bytes {
        plan.dailyAllowance(usedBeforeToday: usedBeforeToday, on: Date(), calendar: calendar)
            .saturatingAdd(dayTopUp(configuration.topUps, planID: plan.id, day: today.day))
    }

    private func locked<Result>(_ body: () -> Result) -> Result {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }
}
