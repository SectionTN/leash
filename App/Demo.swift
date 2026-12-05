#if DEBUG
    import Foundation
    import LeashCore

    /// Sample plans and a sample day for debug builds launched with `-LeashDemo YES`. Nothing reaches macOS or the extension.
    enum Demo {
        /// Read from this launch's arguments only, so a saved default never turns it on for later launches.
        static let isOn: Bool = {
            let arguments = ProcessInfo.processInfo.arguments
            guard let flag = arguments.firstIndex(of: "-LeashDemo"), flag + 1 < arguments.count else { return false }
            return ["yes", "true", "1"].contains(arguments[flag + 1].lowercased())
        }()

        private static let started = Date()
        private static let network = NetworkID(
            interfaceType: .wifi, gatewayMACBytes: [0xa4, 0x83, 0xe7, 0x2b, 0x91, 0x1c])!
        private static let homeNetwork = NetworkID(
            interfaceType: .wifi, gatewayMACBytes: [0x3c, 0x52, 0xa1, 0x07, 0x6e, 0xd0])!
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

        /// Megabytes used today, 600 in all.
        private static let megabytes: [(app: AppKey, used: Bytes)] = [
            (safari, 254), (xcode, 200), (mail, 74), (node, 22), (music, 20), (.other, 12), (dns, 9), (trustd, 5),
            (apsd, 3), (timed, 1), (tv, 0),
        ]
        /// Apps that tried to connect, and how many minutes before launch.
        private static let attempts: [(app: AppKey, minutesAgo: Double)] = [(podcasts, 5), (xcode, 16), (tv, 34)]
        private static let countedBeforeToday = 17 * Bytes.gigabyte

        /// A 30 GB plan 17 days in, so today's allowance is 1 GB, and a second plan the Mac isn't on.
        static var configuration: FilterConfiguration {
            let calendar = Calendar.leash
            let day = { (daysAgo: Int) in
                CalendarDay(calendar.date(byAdding: .day, value: -daysAgo, to: started) ?? started, calendar: calendar)
            }
            let hotspot = Plan(
                id: hotspotID, name: "iPhone hotspot", size: 30 * .gigabyte, periodDays: 30, startDay: day(17),
                networks: [network])
            let home = Plan(
                id: homeID, name: "Home router", size: 100 * .gigabyte, periodDays: 30, startDay: day(5),
                networks: [homeNetwork])
            var rules: [AppKey: AppRule] = [
                safari: AppRule(state: .allowed), xcode: AppRule(state: .allowed, dailyLimit: 200 * .megabyte),
                mail: AppRule(state: .allowed), music: AppRule(state: .allowed),
                node: AppRule(state: .allowed, dailyLimit: 50 * .megabyte), tv: AppRule(state: .blocked),
            ]
            var homeRules: [AppKey: AppRule] = [
                safari: AppRule(state: .allowed), mail: AppRule(state: .allowed), tv: AppRule(state: .allowed),
                music: AppRule(state: .blocked),
            ]
            for app in AppleBasics.essentials {
                rules[app] = AppRule(state: .essential)
                homeRules[app] = AppRule(state: .essential)
            }
            return FilterConfiguration(
                plans: [hotspot, home], rules: [hotspotID: rules, homeID: homeRules], topUps: [],
                countLocalTraffic: false)
        }

        /// What the extension would report for this configuration, worked out with the rules it uses.
        static func snapshot(for configuration: FilterConfiguration, at now: Date) -> FilterSnapshot {
            guard let plan = configuration.plans.first(where: { $0.covers(network) }) else {
                return FilterSnapshot(
                    configured: true, network: network, planID: nil, counting: .off, todayTotal: .zero,
                    todayLimit: nil, apps: [], blockedAttempts: [:], isExpensive: true)
            }
            let calendar = Calendar.leash
            let today = CalendarDay(now, calendar: calendar)
            let rules = configuration.rules[plan.id] ?? [:]
            let usage = Dictionary(
                uniqueKeysWithValues: megabytes.map {
                    ($0.app, UsageTotals(bytesIn: $0.used * .megabyte, bytesOut: 0))
                })
            let planDay = PlanDay(plan: plan, day: today, countedBeforeToday: countedBeforeToday, todayPerApp: usage)
            let limit = planDay.todayLimit(topUps: configuration.topUps, calendar: calendar)
            let total = megabytes.reduce(0) { $0 + $1.used } * .megabyte
            let extra = appTopUps(configuration.topUps, planID: plan.id, day: today)

            func drop(_ app: AppKey) -> DropReason? {
                let rule = effectiveRule(for: app, in: rules)
                let context = UsageContext(
                    todayBytes: total, todayLimit: limit, appTodayBytes: usage[app]?.total ?? 0,
                    appLimit: rule?.dailyLimit.map { $0.saturatingAdd(extra[app] ?? 0) })
                guard case .drop(let reason) = decide(state: rule?.state, onPlan: true, usage: context) else {
                    return nil
                }
                return reason
            }

            let apps = megabytes.map { entry -> AppSnapshot in
                let reason = drop(entry.app)
                return AppSnapshot(
                    app: entry.app, today: usage[entry.app] ?? .zero, rule: effectiveRule(for: entry.app, in: rules),
                    cut: reason == .appLimit || reason == .allowance ? reason : nil)
            }
            let tried = attempts.filter { drop($0.app) != nil }.map {
                ($0.app, started.addingTimeInterval(-$0.minutesAgo * 60))
            }
            return FilterSnapshot(
                configured: true, network: network, planID: plan.id, counting: .packets,
                todayTotal: UsageTotals(bytesIn: total, bytesOut: 0), todayLimit: limit, apps: apps,
                blockedAttempts: Dictionary(uniqueKeysWithValues: tried),
                period: planDay.periodSnapshot(calendar: calendar), isExpensive: true)
        }
    }
#endif
