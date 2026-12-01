import Foundation
import Testing

@testable import LeashCore

struct FilterConfigurationTests {
    let hotspot = NetworkID(interfaceType: .wifi, gatewayMACBytes: [0x5e, 0xcc, 0xf5, 0x31, 0x65, 0xb1])!
    let claude = AppKey.identifier("com.anthropic.claude-code")

    var plan: Plan {
        Plan(
            id: UUID(uuidString: "6F9619FF-8B86-D011-B42D-00C04FC964FF")!, name: "Home 4G", size: 30 * .gigabyte,
            periodDays: 30, startDay: CalendarDay(year: 2026, month: 11, day: 16), networks: [hotspot])
    }

    @Test func configurationRoundTripsThroughJSON() throws {
        let configuration = FilterConfiguration(
            plans: [plan],
            rules: [
                plan.id: [
                    claude: AppRule(state: .allowed, dailyLimit: 500 * .megabyte),
                    .named("curl"): AppRule(state: .blocked),
                    .simulator: AppRule(state: .essential),
                ]
            ],
            topUps: [
                TopUp(
                    planID: plan.id, day: CalendarDay(year: 2026, month: 11, day: 30), app: claude, bytes: .defaultTopUp
                )
            ],
            countLocalTraffic: false)
        let decoded = try JSONDecoder.leash.decode(
            FilterConfiguration.self, from: JSONEncoder.leash.encode(configuration))
        #expect(decoded == configuration)
    }

    @Test func emptyConfigurationHasNoPlans() {
        #expect(FilterConfiguration.empty.plans.isEmpty)
        #expect(!FilterConfiguration.empty.countLocalTraffic)
    }

    var snapshot: FilterSnapshot {
        FilterSnapshot(
            configured: true, network: hotspot, planID: plan.id, counting: .packets,
            todayTotal: UsageTotals(bytesIn: 900, bytesOut: 100), todayLimit: .gigabyte,
            apps: [
                AppSnapshot(
                    app: claude, today: UsageTotals(bytesIn: 800, bytesOut: 90),
                    rule: AppRule(state: .allowed, dailyLimit: 500 * .megabyte), cut: nil),
                AppSnapshot(app: .named("curl"), today: .zero, rule: nil, cut: .unknown),
                AppSnapshot(app: .other, today: UsageTotals(bytesIn: 100, bytesOut: 10), rule: nil, cut: nil),
            ],
            blockedAttempts: [.named("curl"): Date(timeIntervalSince1970: 1_800_000_000)])
    }

    @Test func snapshotRoundTripsThroughJSON() throws {
        let decoded = try JSONDecoder.leash.decode(FilterSnapshot.self, from: JSONEncoder.leash.encode(snapshot))
        #expect(decoded == snapshot)
    }

    @Test func snapshotTellsAnUnconfiguredExtension() throws {
        var unconfigured = snapshot
        unconfigured.configured = false
        let decoded = try JSONDecoder.leash.decode(FilterSnapshot.self, from: JSONEncoder.leash.encode(unconfigured))
        #expect(!decoded.configured)
    }

    @Test func snapshotHasNoHostField() throws {
        let json = String(decoding: try JSONEncoder.leash.encode(snapshot), as: UTF8.self)
        #expect(!json.contains("remote"))
        #expect(!json.contains("host"))
    }
}
