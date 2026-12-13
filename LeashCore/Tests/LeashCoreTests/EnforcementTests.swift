import Foundation
import Testing

@testable import LeashCore

struct EnforcementTests {
    let claude = AppKey.identifier("com.anthropic.claude-code")
    let dia = AppKey.signed(team: "DIA", identifier: "company.thebrowser.dia")
    let dns = AppKey.signed(team: "apple", identifier: "com.apple.mDNSResponder")

    @Test func appOverItsOwnLimitIsCut() {
        let cut = appsToCut(
            rules: [claude: AppRule(state: .allowed, dailyLimit: 500 * .megabyte)],
            appToday: [claude: 500 * .megabyte], appsWithFlows: [], appTopUps: [:], todayBytes: 600 * .megabyte,
            todayLimit: .gigabyte)
        #expect(cut == [claude: .appLimit])
    }

    @Test func allowanceCutsAllowedButNotEssential() {
        let cut = appsToCut(
            rules: [dia: AppRule(state: .allowed), dns: AppRule(state: .essential)],
            appToday: [dia: 900 * .megabyte, dns: 1 * .megabyte], appsWithFlows: [], appTopUps: [:],
            todayBytes: .gigabyte,
            todayLimit: .gigabyte)
        #expect(cut == [dia: .allowance])
    }

    @Test func topUpRaisesTheAppLimit() {
        let cut = appsToCut(
            rules: [claude: AppRule(state: .allowed, dailyLimit: 500 * .megabyte)],
            appToday: [claude: 600 * .megabyte], appsWithFlows: [], appTopUps: [claude: .defaultTopUp],
            todayBytes: 600 * .megabyte,
            todayLimit: .gigabyte)
        #expect(cut == [:])
    }

    @Test func otherIsNeverCut() {
        let cut = appsToCut(
            rules: [:], appToday: [.other: 5 * .gigabyte], appsWithFlows: [], appTopUps: [:], todayBytes: 5 * .gigabyte,
            todayLimit: .gigabyte)
        #expect(cut == [:])
    }

    @Test func unknownAppsWithTrafficAreCut() {
        let cut = appsToCut(
            rules: [:], appToday: [.named("curl"): 10], appsWithFlows: [], appTopUps: [:], todayBytes: 10,
            todayLimit: .gigabyte)
        #expect(cut == [.named("curl"): .unknown])
    }

    @Test func blockedAppsAreCutEvenWithoutTraffic() {
        let cut = appsToCut(
            rules: [dia: AppRule(state: .blocked)], appToday: [:], appsWithFlows: [], appTopUps: [:], todayBytes: 0,
            todayLimit: .gigabyte)
        #expect(cut == [dia: .blocked])
    }

    @Test func appleBasicsAreEssentialWithoutARule() {
        #expect(effectiveRule(for: dns, in: [:]) == AppRule(state: .essential))
        let cut = appsToCut(
            rules: [:], appToday: [dns: 2 * .gigabyte], appsWithFlows: [dns], appTopUps: [:],
            todayBytes: 2 * .gigabyte, todayLimit: .gigabyte)
        #expect(cut == [:])
    }

    @Test func theUsersRuleForAnAppleBasicWins() {
        let blocked = AppRule(state: .blocked)
        #expect(effectiveRule(for: dns, in: [dns: blocked]) == blocked)
        let cut = appsToCut(
            rules: [dns: blocked], appToday: [:], appsWithFlows: [], appTopUps: [:], todayBytes: 0,
            todayLimit: .gigabyte)
        #expect(cut == [dns: .blocked])
    }

    @Test func allowAndCountStopsANewAppOnlyAtTheAllowance() {
        func cut(_ todayBytes: Bytes) -> [AppKey: DropReason] {
            appsToCut(
                rules: [dia: AppRule(state: .blocked)], appToday: [claude: 10], appsWithFlows: [claude],
                appTopUps: [:], todayBytes: todayBytes, todayLimit: 100, newApps: .allowAndCount)
        }
        #expect(cut(10) == [dia: .blocked])
        #expect(cut(100) == [claude: .allowance, dia: .blocked])
        #expect(cut(100)[dns] == nil)
    }

    @Test func unknownAppHoldingAFlowIsCutBeforeItsFirstByte() {
        let cut = appsToCut(
            rules: [:], appToday: [:], appsWithFlows: [.named("curl")], appTopUps: [:], todayBytes: 0,
            todayLimit: .gigabyte)
        #expect(cut == [.named("curl"): .unknown])
    }
}
