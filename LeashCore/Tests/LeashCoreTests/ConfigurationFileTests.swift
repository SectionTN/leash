import Foundation
import Testing

@testable import LeashCore

struct ConfigurationFileTests {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    var file: ConfigurationFile { ConfigurationFile(url: folder.appendingPathComponent("configuration.json")) }

    init() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    let saved: FilterConfiguration = {
        let plan = Plan(
            name: "Home 4G", size: 30 * .gigabyte, periodDays: 30, startDay: CalendarDay(year: 2026, month: 11, day: 16)
        )
        return FilterConfiguration(
            plans: [plan], rules: [plan.id: [.named("curl"): AppRule(state: .blocked)]], topUps: [],
            countLocalTraffic: false)
    }()

    @Test func missingFileIsAFreshStart() throws {
        #expect(try file.load() == .empty)
    }

    @Test func savedConfigurationLoadsBack() throws {
        try file.save(saved)
        #expect(try file.load() == saved)
    }

    @Test func unreadableFileThrowsInsteadOfLoadingEmpty() throws {
        try Data("{\"plans\":".utf8).write(to: file.url)
        #expect(throws: (any Error).self) { try file.load() }
    }

    @Test func settingAsideKeepsTheBytesAndFreesThePath() throws {
        let bytes = Data("{\"plans\":".utf8)
        try bytes.write(to: file.url)
        let aside = try file.setAside(at: Date(timeIntervalSince1970: 1_800_000_000))
        #expect(aside.lastPathComponent == "configuration-unreadable-1800000000.json")
        #expect(try Data(contentsOf: aside) == bytes)
        #expect(try file.load() == .empty)
    }
}
