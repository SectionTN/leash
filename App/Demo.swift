#if DEBUG
    import Foundation
    import LeashCore

    /// Sample data for the isolated preview and Debug launches with `-LeashDemo YES`.
    enum Demo {
        static let isPreview = Bundle.main.bundleIdentifier == "me.sectiontn.leash.preview"

        /// A saved default must never switch a normal launch to the demo.
        static let isOn: Bool = {
            if isPreview { return true }
            let arguments = ProcessInfo.processInfo.arguments
            guard let flag = arguments.firstIndex(of: "-LeashDemo"), flag + 1 < arguments.count else { return false }
            return ["yes", "true", "1"].contains(arguments[flag + 1].lowercased())
        }()

        enum Screen: String {
            case plans, history, hours, other, off, edit, add, setup, settings, appearance, notifications
        }

        static let screen: Screen? = isOn ? value(after: "-LeashDemoScreen", else: isPreview ? .plans : nil) : nil

        /// How the day and Leash stand.
        enum State: String {
            case room, low, spent, paused, countOnly, over, firstUse, long, noPlan, offline, off, unreachable,
                setupNeeded

            /// The day is nearly over, so every request is answered and no app has a limit of its own.
            fileprivate var isLate: Bool { self == .low || self == .spent || self == .over }
            var isSetUp: Bool { self != .setupNeeded }
        }

        static let state: State =
            isOn ? value(after: "-LeashDemoState", else: nil) ?? (screen == .off ? .off : .room) : .room

        /// Where setup stands when its window opens. Without one the extension and the filter are on.
        enum Setup: String {
            case welcome, checkFailed, installing, stillWaiting, restart, wrongFolder, failed, recovery, declined,
                connecting, unidentified, owned
        }

        static let setup: Setup? = value(after: "-LeashDemoSetup", else: nil)

        /// What macOS says about the extension.
        static var phase: ExtensionPhase {
            switch setup {
            case .welcome, .recovery: .notInstalled
            case .checkFailed: .checkFailed
            case .installing: .installing
            case .stillWaiting: .waitingForApproval(since: started - 120)
            case .restart: .needsRestart
            case .wrongFolder: .wrongFolder
            case .failed: .failed("The sample request was refused.")
            case .declined, .connecting, .unidentified, .owned, nil: .active
            }
        }

        /// The filter has its permission.
        static var isAllowed: Bool {
            state.isSetUp && setup != .declined && (phase == .active || setup == .recovery)
        }

        /// Holds the welcome at a moment, in seconds.
        static let welcomeSeconds: Double? = text(after: "-LeashDemoWelcome").flatMap(Double.init)

        /// Every save fails, as on a full disk.
        static let savesFail = isOn && ProcessInfo.processInfo.arguments.contains("-LeashDemoSaveFails")

        /// The height the popover, setup and the sheets of a plan may take, as on a smaller screen.
        static let room: CGFloat? = text(after: "-LeashDemoRoom").flatMap(Double.init).map { CGFloat($0) }

        /// The size the main window opens at, written as 760x950.
        static let windowSize: CGSize? = text(after: "-LeashDemoSize").flatMap { size in
            let sides = size.split(separator: "x").compactMap { Double($0) }
            return sides.count == 2 ? CGSize(width: sides[0], height: sides[1]) : nil
        }

        /// The length of the hotspot plan's periods. A plan with its own length also has an earlier period.
        private static let days: Int? = text(after: "-LeashDemoDays").flatMap { Int($0) }.map { min(365, max(1, $0)) }

        /// The user added 2 GB to the hotspot plan's period to match the carrier.
        private static let isCorrected = isOn && ProcessInfo.processInfo.arguments.contains("-LeashDemoCorrected")

        /// How a read of the saved hours ends.
        private enum Reads: String {
            case empty, slow, failed, unsupported
        }

        private static let reads: Reads? = value(after: "-LeashDemoHistory", else: nil)

        /// What stands after a flag on the command line of a demo.
        private static func text(after flag: String) -> String? {
            let arguments = ProcessInfo.processInfo.arguments
            guard isOn, let index = arguments.firstIndex(of: flag), index + 1 < arguments.count else { return nil }
            return arguments[index + 1]
        }

        /// A flag's value. `other` stands in for a missing flag, never for a misspelt value.
        private static func value<Value: RawRepresentable<String>>(after flag: String, else other: Value?) -> Value? {
            text(after: flag).map { Value(rawValue: $0) } ?? other
        }

        private static let started = Date()
        private static let historyStatus = HistoryStatus()
        private static let hotspotNetwork = NetworkID(
            interfaceType: .wifi, gatewayMACBytes: [0xa4, 0x83, 0xe7, 0x2b, 0x91, 0x1c])!
        private static let homeNetwork = NetworkID(
            interfaceType: .wifi, gatewayMACBytes: [0x3c, 0x52, 0xa1, 0x07, 0x6e, 0xd0])!
        private static let cafeNetwork = NetworkID(
            interfaceType: .wifi, gatewayMACBytes: [0x70, 0x4f, 0x57, 0x9d, 0x12, 0x33])!
        /// The network the Mac is on.
        private static let network: NetworkID? =
            switch state {
            case .offline: nil
            case _ where setup == .unidentified: nil
            case .noPlan: cafeNetwork
            default: hotspotNetwork
            }
        private static let hotspotID = UUID(uuidString: "6F9619FF-8B86-D011-B42D-00C04FC964FF")!
        private static let homeID = UUID(uuidString: "0E984725-C51C-4BF4-9960-E1C80E27ABA0")!

        private static let safari = AppKey.signed(team: "apple", identifier: "com.apple.Safari")
        private static let xcode = AppKey.signed(team: "59GAB85EFG", identifier: "com.apple.dt.Xcode")
        private static let mail = AppKey.signed(team: "apple", identifier: "com.apple.mail")
        private static let music = AppKey.signed(team: "apple", identifier: "com.apple.Music")
        private static let node = AppKey.named("node")
        private static let podcasts = AppKey.signed(team: "apple", identifier: "com.apple.podcasts")
        private static let tv = AppKey.signed(team: "apple", identifier: "com.apple.TV")
        private static let dns = AppKey.signed(team: "apple", identifier: "com.apple.mDNSResponder")
        private static let trustd = AppKey.signed(team: "apple", identifier: "com.apple.trustd")
        private static let apsd = AppKey.signed(team: "apple", identifier: "com.apple.apsd")
        private static let timed = AppKey.signed(team: "apple", identifier: "com.apple.timed")

        /// The apps setup offers. Two of them, or as many as the command line asks for.
        static var openApps: [OpenApp] {
            let apps = [
                OpenApp(key: mail, name: "Mail"), OpenApp(key: safari, name: "Safari"),
                OpenApp(key: music, name: "Music"), OpenApp(key: podcasts, name: "Podcasts"),
                OpenApp(key: tv, name: "TV"), OpenApp(key: xcode, name: "Xcode"),
                OpenApp(key: .signed(team: "apple", identifier: "com.apple.Notes"), name: "Notes"),
                OpenApp(key: .signed(team: "apple", identifier: "com.apple.Maps"), name: "Maps"),
            ]
            return Array(apps.prefix(text(after: "-LeashDemoApps").flatMap { Int($0) }.map { max(0, $0) } ?? 2))
        }

        /// Megabytes used today: 860 when low, 1,000 when spent, 1,300 when over, none on the first use, else 600.
        private static let megabytes: [(app: AppKey, used: Bytes)] = {
            let used: [Bytes] =
                switch state {
                case .low: [390, 200, 150, 40, 30, 20, 15, 9, 5, 1, 0]
                case .spent: [530, 200, 140, 50, 40, 17, 12, 6, 4, 1, 0]
                case .over: [530, 200, 440, 50, 40, 17, 12, 6, 4, 1, 0]
                case .firstUse: Array(repeating: 0, count: 11)
                default: [254, 200, 74, 22, 20, 12, 9, 5, 3, 1, 0]
                }
            return Array(zip([safari, xcode, mail, node, music, .other, dns, trustd, apsd, timed, tv], used))
        }()
        /// Apps that tried to connect, and how many minutes before launch.
        private static let attempts: [(app: AppKey, minutesAgo: Double)] =
            state.isLate || state == .firstUse ? [] : [(podcasts, 5), (xcode, 16), (tv, 34)]
        private static let homeDays = 5
        private static let longName = "The hotspot of my old phone, kept for the train and the summer house"
        /// Leaves 1,023.9 GB today after 1,020 GB in the days before, as long as the figures get.
        private static let longSize: Bytes = 14_338_500 * .megabyte

        /// A 30 GB plan 17 days in, so today's allowance is 1 GB, and a second plan the Mac isn't on.
        static var configuration: FilterConfiguration {
            if screen == .setup || !state.isSetUp { return .empty }
            let calendar = Calendar.leash
            let day = { (daysAgo: Int) in
                CalendarDay(calendar.date(byAdding: .day, value: -daysAgo, to: started) ?? started, calendar: calendar)
            }
            let hotspot = Plan(
                id: hotspotID, name: state == .long ? longName : "iPhone hotspot",
                size: state == .long ? longSize : Bytes(days ?? 30) * .gigabyte, periodDays: days ?? 30,
                startDay: day(hotspotDays), networks: [hotspotNetwork],
                correction: isCorrected
                    ? UsageCorrection(periodStart: day(hotspotDays % (days ?? 30)), bytes: 2 * .gigabyte) : nil)
            let home = Plan(
                id: homeID, name: "Home router", size: 100 * .gigabyte, periodDays: 30, startDay: day(homeDays),
                networks: [homeNetwork])
            // An always allowed app is what takes a day past its allowance.
            let mailState: AppState = state == .over ? .essential : .allowed
            var rules: [AppKey: AppRule] = [
                safari: AppRule(state: .allowed),
                xcode: AppRule(state: .allowed, dailyLimit: state.isLate ? nil : 200 * .megabyte),
                mail: AppRule(state: mailState), music: AppRule(state: .allowed),
                node: AppRule(state: .allowed, dailyLimit: state.isLate ? nil : 50 * .megabyte),
                tv: AppRule(state: .blocked),
            ]
            var homeRules: [AppKey: AppRule] = [
                safari: AppRule(state: .allowed), mail: AppRule(state: .allowed), tv: AppRule(state: .allowed),
                music: AppRule(state: .blocked),
            ]
            for app in AppleBasics.essentials {
                rules[app] = AppRule(state: .essential)
                homeRules[app] = AppRule(state: .essential)
            }
            let savedOnly = screen == .add || screen == .off
            let pause: Pause? =
                switch state {
                case .paused: Pause(mode: .full, until: started.addingTimeInterval(40 * 60))
                case .countOnly: Pause(mode: .countOnly)
                default: nil
                }
            return FilterConfiguration(
                plans: savedOnly ? [home] : [hotspot, home],
                rules: savedOnly ? [homeID: homeRules] : [hotspotID: rules, homeID: homeRules], topUps: [],
                countLocalTraffic: false, pause: pause)
        }

        /// Units of 1/70 GB, 17 GB over the first 17 days.
        private static let dayUnits: [Bytes] = [56, 84, 42, 98, 63, 70, 77, 49, 91, 70, 63, 84, 56, 77, 70, 63, 77]
        /// The days before today: 17, or 17 thirtieths of a period with a whole period before it.
        private static let hotspotDays = days.map { $0 + $0 * dayUnits.count / 30 } ?? dayUnits.count
        /// How a sample day fills up by hour: quiet at night, busiest in the afternoon.
        private static let hourShares: [Bytes] = [
            1, 1, 1, 1, 1, 2, 9, 31, 44, 62, 84, 68, 41, 52, 93, 104, 71, 59, 46, 65, 62, 51,
        ]
        private static let tools = [
            "curl", "git", "brew", "python3", "ruby", "ssh", "npm", "swift", "pod", "gradle", "adb", "ffmpeg",
        ]
        /// Relative weights for earlier days, including twelve small tools.
        private static let appShares: [(app: AppKey, share: Bytes)] =
            [(safari, 79), (xcode, 31), (mail, 16), (music, 14), (node, 9), (dns, 5), (.other, 4)]
            + tools.map { (AppKey.named($0), 1) }

        /// Round the boundaries so the parts always add up to the original byte count.
        private static func portions(of bytes: Bytes, weights: [Bytes]) -> [Bytes] {
            let total = weights.reduce(0, +)
            var weight: Bytes = 0
            var previous: Bytes = 0
            return weights.map {
                weight += $0
                let end = bytes * weight / total
                defer { previous = end }
                return end - previous
            }
        }

        private static func traffic(_ bytes: Bytes) -> UsageTotals {
            let sent = bytes / 10
            return UsageTotals(bytesIn: bytes - sent, bytesOut: sent)
        }

        private static let todayApps = megabytes.map {
            AppUsage(app: $0.app, totals: traffic($0.used * .megabyte))
        }

        /// Editing the billing dates changes which days count, never the traffic on those days.
        private static func pastDays(for id: UUID, before today: Date, calendar: Calendar) -> [(Date, Bytes)] {
            guard id == hotspotID || id == homeID, reads != .empty else { return [] }
            let count = id == hotspotID ? hotspotDays : homeDays
            let scale: Bytes = id == homeID ? 3 : state == .long ? 60 : 1
            return (0..<count).compactMap { index in
                guard let date = calendar.date(byAdding: .day, value: index - count, to: today) else { return nil }
                let units = dayUnits[index % dayUnits.count]
                return (calendar.startOfDay(for: date), units * scale * .gigabyte / 70)
            }
        }

        /// The extension's answer to a request for a plan's saved hours.
        static func answer(_ request: HistoryRequest, configuration: FilterConfiguration, at now: Date) async
            -> Result<UsageHistory, HistoryFailure>
        {
            switch reads {
            case .empty: return .success(UsageHistory(hours: [], apps: [], firstHour: nil))
            case .failed: return .failure(.refused("The sample history can't be read."))
            case .unsupported: return .failure(.unsupported)
            case .slow: try? await Task.sleep(for: .seconds(6))
            case nil: break
            }
            return .success(history(request, configuration: configuration, at: now))
        }

        /// What the extension's store would hold for a sample plan: every past day of the plan, and today so far.
        static func history(_ request: HistoryRequest, configuration: FilterConfiguration, at now: Date) -> UsageHistory
        {
            guard let plan = configuration.plans.first(where: { $0.id == request.planID }),
                plan.id == hotspotID || plan.id == homeID
            else {
                return UsageHistory(hours: [], apps: [], firstHour: nil)
            }
            let calendar = Calendar.leash
            let today = calendar.startOfDay(for: now)
            var hours: [HourUsage] = []
            var firstHour: Date?
            var ledger = UsageLedger()
            let weights = appShares.map(\.share)

            /// Records a day by app, and its bytes by hour up to `hour`. The date moves the busy hours a little.
            func record(_ day: Date, through hour: Int = hourShares.count - 1, apps: @autoclosure () -> [AppUsage]) {
                if firstHour == nil { firstHour = day }
                guard day >= request.from, day < request.to else { return }
                var totals = UsageTotals.zero
                for entry in apps() where entry.totals.total > 0 {
                    ledger.record(
                        app: entry.app, planID: plan.id, bytesIn: entry.totals.bytesIn,
                        bytesOut: entry.totals.bytesOut, at: day, calendar: calendar)
                    totals.bytesIn += entry.totals.bytesIn
                    totals.bytesOut += entry.totals.bytesOut
                }
                let date = calendar.component(.day, from: day)
                let shares = hourShares.prefix(hour + 1).enumerated().map { index, share in
                    share * [3, 6, 1, 5, 2][(date * 3 + index * 2) % 5]
                }
                let received = portions(of: totals.bytesIn, weights: shares)
                let sent = portions(of: totals.bytesOut, weights: shares)
                for (index, bytes) in zip(received, sent).enumerated() {
                    guard let start = calendar.date(byAdding: .hour, value: index, to: day) else { continue }
                    hours.append(HourUsage(start: start, totals: UsageTotals(bytesIn: bytes.0, bytesOut: bytes.1)))
                }
            }

            func pastApps(_ bytes: Bytes) -> [AppUsage] {
                zip(appShares, portions(of: bytes, weights: weights)).map { entry, amount in
                    AppUsage(app: entry.app, totals: traffic(amount))
                }
            }

            for (day, bytes) in pastDays(for: plan.id, before: today, calendar: calendar) {
                record(day, apps: pastApps(bytes))
            }
            if plan.id == hotspotID {
                record(today, through: calendar.component(.hour, from: now), apps: todayApps)
            }
            let apps = ledger.ranking(planID: plan.id, from: request.from, to: request.to)
            return UsageHistory(hours: hours, apps: apps, firstHour: firstHour)
        }

        /// What the extension would report for this configuration, worked out with the rules it uses.
        static func snapshot(for configuration: FilterConfiguration, at now: Date) -> FilterSnapshot {
            guard let network, let plan = configuration.plans.first(where: { $0.covers(network) }) else {
                return FilterSnapshot(
                    configured: true, network: network, planID: setup == .owned ? hotspotID : nil, counting: .off,
                    todayTotal: .zero, todayLimit: nil, apps: [], blockedAttempts: [:], isExpensive: true,
                    historyStatus: historyStatus)
            }
            let calendar = Calendar.leash
            let today = CalendarDay(now, calendar: calendar)
            let rules = configuration.rules[plan.id] ?? [:]
            let entries = plan.id == hotspotID ? todayApps : []
            let attempts = plan.id == hotspotID ? Self.attempts : []
            let start = plan.period(containing: now, calendar: calendar).start
            let past = pastDays(for: plan.id, before: today.start(in: calendar), calendar: calendar)
            let countedBeforeToday = past.reduce(Bytes(0)) { sum, entry in
                entry.0 >= start ? sum + entry.1 : sum
            }
            let usage = Dictionary(uniqueKeysWithValues: entries.map { ($0.app, $0.totals) })
            let planDay = PlanDay(plan: plan, day: today, countedBeforeToday: countedBeforeToday, todayPerApp: usage)
            let limit = planDay.todayLimit(topUps: configuration.topUps, calendar: calendar)
            let total = planDay.today.total
            let extra = appTopUps(configuration.topUps, planID: plan.id, day: today)

            func drop(_ app: AppKey) -> DropReason? {
                let rule = effectiveRule(for: app, in: rules, leash: nil)
                let context = UsageContext(
                    todayBytes: total.total, todayLimit: limit, appTodayBytes: usage[app]?.total ?? 0,
                    appLimit: rule?.dailyLimit.map { $0.saturatingAdd(extra[app] ?? 0) })
                guard
                    case .drop(let reason) = decide(
                        state: rule?.state, onPlan: true, newApps: plan.newApps ?? configuration.newApps, usage: context
                    )
                else {
                    return nil
                }
                return reason
            }

            let apps = entries.map { entry -> AppSnapshot in
                let reason = drop(entry.app)
                return AppSnapshot(
                    app: entry.app, today: entry.totals,
                    rule: effectiveRule(for: entry.app, in: rules, leash: nil),
                    cut: reason == .appLimit || reason == .allowance ? reason : nil)
            }
            let tried = attempts.filter { drop($0.app) != nil }.map {
                ($0.app, started.addingTimeInterval(-$0.minutesAgo * 60))
            }
            return FilterSnapshot(
                configured: true, network: network, planID: plan.id, counting: .packets,
                todayTotal: total, todayLimit: limit, apps: apps,
                blockedAttempts: Dictionary(uniqueKeysWithValues: tried),
                period: planDay.periodSnapshot(calendar: calendar), isExpensive: true, historyStatus: historyStatus)
        }
    }
#endif
