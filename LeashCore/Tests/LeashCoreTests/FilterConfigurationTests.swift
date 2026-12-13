import Foundation
import Testing

@testable import LeashCore

struct FilterConfigurationTests {
    @Test func removingARuleNamesTheChoiceTheExtensionUses() {
        var config = SampleDay().configuration
        config.newApps = .allowAndCount
        var snapshot = SampleDay().snapshot
        snapshot.serviceVersion = 1
        #expect(config.effectiveNewApps(for: snapshot).resetRuleTitle == "Ask Me Again")
        snapshot.serviceVersion = FilterSnapshot.currentServiceVersion
        #expect(config.effectiveNewApps(for: snapshot).resetRuleTitle == "Use Allow and Count")
    }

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

    @Test func missingOrDamagedWriteStatusDoesNotClaimAllUsageWasSaved() throws {
        var full = snapshot
        full.historyStatus = HistoryStatus()
        full.historyStatus?.unsavedPlans = [UUID()]
        let encoded = try JSONEncoder.leash.encode(full)
        #expect(try JSONDecoder.leash.decode(FilterSnapshot.self, from: encoded) == full)
        var fields = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        for value in [nil, ["invalid"]] as [Any?] {
            fields["historyStatus"] = value
            let decoded = try JSONDecoder.leash.decode(
                FilterSnapshot.self, from: JSONSerialization.data(withJSONObject: fields))
            #expect(decoded.historyStatus == nil)
            #expect(decoded.answersHistory)
        }
    }

    @Test func snapshotTellsAnUnconfiguredExtension() throws {
        var unconfigured = snapshot
        unconfigured.configured = false
        let decoded = try JSONDecoder.leash.decode(FilterSnapshot.self, from: JSONEncoder.leash.encode(unconfigured))
        #expect(!decoded.configured)
    }

    @Test func snapshotWithPeriodRoundTrips() throws {
        var full = snapshot
        full.period = PeriodSnapshot(
            start: CalendarDay(year: 2026, month: 11, day: 16), end: CalendarDay(year: 2026, month: 12, day: 16),
            daysLeft: 15, countedBeforeToday: 14 * .gigabyte, usedBeforeToday: 15 * .gigabyte)
        full.checkingNetwork = true
        full.isExpensive = true
        full.storage = .failing
        let decoded = try JSONDecoder.leash.decode(FilterSnapshot.self, from: JSONEncoder.leash.encode(full))
        #expect(decoded == full)
    }

    @Test func anOldSnapshotDecodesWithDefaults() throws {
        var fields = try #require(
            JSONSerialization.jsonObject(with: JSONEncoder.leash.encode(snapshot)) as? [String: Any])
        for key in ["period", "checkingNetwork", "isExpensive", "storage"] { fields[key] = nil }
        let decoded = try JSONDecoder.leash.decode(
            FilterSnapshot.self, from: JSONSerialization.data(withJSONObject: fields))
        #expect(decoded.period == nil)
        #expect(!decoded.checkingNetwork)
        #expect(!decoded.isExpensive)
        #expect(decoded.storage == .saved)
        #expect(decoded.todayTotal == snapshot.todayTotal)
    }

    @Test func anOldConfigurationDecodes() throws {
        let json = #"""
            {"plans":[{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","name":"Home 4G","size":30000000000,
            "periodDays":30,"startDay":{"year":2026,"month":11,"day":16},"networks":[]}],
            "rules":[],"topUps":[],"countLocalTraffic":false}
            """#
        let decoded = try JSONDecoder.leash.decode(FilterConfiguration.self, from: Data(json.utf8))
        #expect(decoded.plans.first?.correction == nil)
        #expect(decoded.plans.first?.name == "Home 4G")
        #expect(decoded.pause == nil)
    }

    @Test func aMissingOrUnknownChoiceBlocksNewApps() throws {
        let sample = SampleDay()
        var allowing = sample.configuration
        allowing.newApps = .allowAndCount
        let encoded = try JSONEncoder.leash.encode(allowing)
        #expect(try JSONDecoder.leash.decode(FilterConfiguration.self, from: encoded) == allowing)
        var object = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        for damaged in [nil, "allowEverything", 1, ["allowAndCount"]] as [Any?] {
            object["newApps"] = damaged
            let decoded = try JSONDecoder.leash.decode(
                FilterConfiguration.self, from: JSONSerialization.data(withJSONObject: object))
            #expect(decoded.newApps == .block)
            #expect(decoded.plans == sample.configuration.plans)
            #expect(decoded.rules == sample.configuration.rules)
        }
    }

    @Test func theChoiceReadsInPlainWords() {
        #expect(NewAppPolicy.allCases.map(\.title) == ["Block Until I Choose", "Allow and Count"])
        #expect(NewAppPolicy.block.caption == "A new app can't use data until you allow it.")
        let basics = " What your Mac needs to stay online keeps working."
        let blocked = "New apps are blocked on this network until you allow them."
        let counted = "New apps can use data on this network and are counted."
        #expect(NewAppPolicy.block.planNote == blocked + basics)
        #expect(NewAppPolicy.allowAndCount.planNote == counted + basics)
        let switchingBack = "When you switch back, you can keep apps that used data today."
        #expect(NewAppPolicy.allowAndCount.caption.hasSuffix(switchingBack))
    }

    @Test func anOldSnapshotAnswersNoHistory() throws {
        let sample = SampleDay()
        let encoded = try JSONEncoder.leash.encode(sample.snapshot)
        var object = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        for damaged in [nil, "2", [2]] as [Any?] {
            object["serviceVersion"] = damaged
            let old = try JSONDecoder.leash.decode(
                FilterSnapshot.self, from: JSONSerialization.data(withJSONObject: object))
            #expect(old.serviceVersion == 1)
            #expect(!old.answersHistory)
            #expect(!old.followsNewAppPolicy)
        }
        #expect(sample.snapshot.serviceVersion == FilterSnapshot.currentServiceVersion)
        #expect(try JSONDecoder.leash.decode(FilterSnapshot.self, from: encoded).followsNewAppPolicy)
    }

    @Test func newPlanNotesDescribeWhatTheInstalledExtensionCanEnforce() {
        let sample = SampleDay()
        var configuration = sample.configuration
        configuration.newApps = .allowAndCount
        var old = sample.snapshot
        old.serviceVersion = 1
        #expect(configuration.effectiveNewApps(for: old) == .block)
        #expect(configuration.effectiveNewApps(for: sample.snapshot) == .allowAndCount)
        #expect(configuration.effectiveNewApps(for: nil) == .allowAndCount)
        #expect(configuration.newApps == .allowAndCount)
    }

    @Test func newAppsWaitUnlessLetThroughByThisExtension() {
        let sample = SampleDay()
        var configuration = sample.configuration
        #expect(sample.snapshot.newAppsWait(for: configuration, at: sample.now))
        configuration.newApps = .allowAndCount
        #expect(!sample.snapshot.newAppsWait(for: configuration, at: sample.now))
        var old = sample.snapshot
        old.serviceVersion = 1
        #expect(old.newAppsWait(for: configuration, at: sample.now))
        configuration.newApps = .block
        configuration.pause = Pause(mode: .countOnly)
        #expect(!old.newAppsWait(for: configuration, at: sample.now))
        configuration.pause = Pause(mode: .countOnly, until: sample.now)
        #expect(old.newAppsWait(for: configuration, at: sample.now))
    }

    @Test func aPauseRoundTrips() throws {
        var configuration = FilterConfiguration.empty
        configuration.pause = Pause(mode: .countOnly, until: Date(timeIntervalSince1970: 1_800_000_000))
        let data = try JSONEncoder.leash.encode(configuration)
        #expect(try JSONDecoder.leash.decode(FilterConfiguration.self, from: data) == configuration)
    }

    @Test func snapshotHasNoHostField() throws {
        let json = String(decoding: try JSONEncoder.leash.encode(snapshot), as: UTF8.self)
        #expect(!json.contains("remote"))
        #expect(!json.contains("host"))
    }
}
