import Foundation

@testable import LeashCore

/// The design's sample day: Tuesday 1 December 2026 at 14:36 UTC, 600 MB into a 1 GB day on "iPhone hotspot".
struct SampleDay {
    let utc = calendar("UTC")
    let network = NetworkID(interfaceType: .wifi, gatewayMACBytes: [0xa4, 0x83, 0xe7, 0x2b, 0x91, 0x1c])!
    let planID = UUID(uuidString: "6F9619FF-8B86-D011-B42D-00C04FC964FF")!
    let safari = AppKey.signed(team: "apple", identifier: "com.apple.Safari")
    let xcode = AppKey.signed(team: "apple", identifier: "com.apple.dt.Xcode")
    let mail = AppKey.signed(team: "apple", identifier: "com.apple.mail")
    let node = AppKey.named("node")
    let dropbox = AppKey.signed(team: "G7HH3F8CAK", identifier: "com.getdropbox.dropbox")
    let slack = AppKey.signed(team: "BQR82RBBHL", identifier: "com.tinyspeck.slackmacgap")
    let dns = AppKey.signed(team: "apple", identifier: "com.apple.mDNSResponder")
    let trustd = AppKey.signed(team: "apple", identifier: "com.apple.trustd")
    let apsd = AppKey.signed(team: "apple", identifier: "com.apple.apsd")
    let timed = AppKey.signed(team: "apple", identifier: "com.apple.timed")
    let leash = AppKey.signed(team: "ABCDE12345", identifier: "me.sectiontn.leash")

    var now: Date { at("14:36") }

    func at(_ time: String) -> Date { day("2026-12-01 \(time)", utc) }

    var plan: Plan {
        Plan(
            id: planID, name: "iPhone hotspot", size: 30 * .gigabyte, periodDays: 30,
            startDay: calendarDay("2026-11-14"), networks: [network])
    }

    var rules: [AppKey: AppRule] {
        [
            safari: AppRule(state: .allowed), xcode: AppRule(state: .allowed, dailyLimit: 200 * .megabyte),
            mail: AppRule(state: .allowed), node: AppRule(state: .allowed, dailyLimit: 50 * .megabyte),
            slack: AppRule(state: .blocked),
        ]
    }

    var configuration: FilterConfiguration {
        FilterConfiguration(plans: [plan], rules: [planID: rules], topUps: [], countLocalTraffic: false)
    }

    var snapshot: FilterSnapshot {
        FilterSnapshot(
            configured: true, network: network, planID: planID, counting: .packets,
            todayTotal: UsageTotals(bytesIn: 600 * .megabyte, bytesOut: 0), todayLimit: .gigabyte,
            apps: [
                line(safari, 274), line(xcode, 200, cut: .appLimit), line(mail, 74), line(node, 22), line(.other, 12),
                line(dns, 9), line(trustd, 5), line(apsd, 3), line(timed, 1), line(slack, 0),
            ],
            blockedAttempts: [dropbox: at("14:31"), slack: at("14:02"), xcode: at("14:20")],
            period: PeriodSnapshot(
                start: calendarDay("2026-11-14"), end: calendarDay("2026-12-14"), daysLeft: 13,
                countedBeforeToday: 17 * .gigabyte, usedBeforeToday: 17 * .gigabyte))
    }

    func line(_ app: AppKey, _ megabytes: Bytes, cut: DropReason? = nil) -> AppSnapshot {
        AppSnapshot(
            app: app, today: UsageTotals(bytesIn: megabytes * .megabyte, bytesOut: 0),
            rule: effectiveRule(for: app, in: rules, leash: nil), cut: cut)
    }

    func digest(
        _ snapshot: FilterSnapshot? = nil, _ configuration: FilterConfiguration? = nil, leash: AppKey? = nil
    ) -> PlanDigest? {
        PlanDigest(
            snapshot: snapshot ?? self.snapshot, configuration: configuration ?? self.configuration, now: now,
            calendar: utc, leash: leash)
    }
}
