import Foundation
import Testing

@testable import LeashCore

struct DiagnosticsTests {
    let sample = SampleDay()
    let home = "/Users/someone"

    var facts: Diagnostics.Facts {
        Diagnostics.Facts(
            app: BundleVersion(short: "1.0", build: "42"), phase: .active,
            extensionVersion: BundleVersion(short: "1.0", build: "41"), filterConfigured: true, filterEnabled: true,
            reachable: true, snapshot: sample.snapshot, lastMessage: "configuration applied")
    }

    /// The JSON that follows the header lines.
    func snapshotJSON(_ text: String) throws -> FilterSnapshot {
        let json = try #require(text.components(separatedBy: "Snapshot:\n").last)
        return try JSONDecoder.leash.decode(FilterSnapshot.self, from: Data(json.utf8))
    }

    @Test func summaryOmitsTheRouterAppsAndLastMessage() {
        var facts = facts
        facts.lastMessage = "A private path: /Users/someone/Downloads"
        facts.phase = .failed("Missing /Users/someone/Downloads")
        let summary = Diagnostics.summary(facts)
        #expect(summary.split(separator: "\n").count == 5)
        #expect(summary.contains("Counting: packets"))
        #expect(!summary.contains("Router"))
        #expect(!summary.contains("a4:83"))
        #expect(!summary.contains("someone"))
        #expect(!summary.contains("Snapshot"))
    }

    @Test func diagnosticsListTheStatesThenTheSnapshot() throws {
        let text = Diagnostics.text(facts, home: home)
        let header = text.components(separatedBy: "\n").prefix(8)
        #expect(
            Array(header) == [
                "Leash 1.0 (42)",
                "Extension: active, version 1.0 (41)",
                "Filter: on",
                "Connection: responding",
                "Counting: packets",
                "Router: a4:83:e7:2b:91:1c",
                "Last message: configuration applied",
                "Snapshot:",
            ])
        #expect(try snapshotJSON(text) == sample.snapshot)
    }

    @Test func diagnosticsWithoutASnapshotSayNone() {
        var facts = facts
        facts.phase = .waitingForApproval(since: sample.now)
        facts.extensionVersion = nil
        facts.filterEnabled = false
        facts.reachable = false
        facts.snapshot = nil
        let text = Diagnostics.text(facts, home: home)
        #expect(text.contains("Extension: waiting for approval since 2026-12-01T14:36:00Z\n"))
        #expect(text.contains("Filter: off\n"))
        #expect(text.contains("Connection: not responding\n"))
        #expect(text.contains("Counting: unknown\n"))
        #expect(text.contains("Router: none\n"))
        #expect(text.hasSuffix("Snapshot: none"))
    }

    @Test func diagnosticsHideTheHomeFolder() {
        var facts = facts
        facts.lastMessage = "Move or delete /Users/someone/Library/Containers/me.sectiontn.leash/configuration.json."
        let text = Diagnostics.text(facts, home: home)
        #expect(
            text.contains("Last message: Move or delete ~/Library/Containers/me.sectiontn.leash/configuration.json."))
        #expect(!text.contains(home))
    }

    @Test func versionsReadFromABundlesInfo() {
        let info: [String: Any] = ["CFBundleShortVersionString": "0.1", "CFBundleVersion": "7"]
        #expect(BundleVersion(info: info) == BundleVersion(short: "0.1", build: "7"))
        #expect(BundleVersion(info: [:]) == nil)
        #expect(BundleVersion(short: "0.1", build: "7").description == "0.1 (7)")
    }
}
