import Foundation

/// The text Copy Diagnostics puts on the pasteboard for a bug report, with the home folder written as ~.
public enum Diagnostics {
    public struct Facts: Equatable, Sendable {
        public var app: BundleVersion?
        public var phase: ExtensionPhase
        public var extensionVersion: BundleVersion?
        public var filterConfigured: Bool?
        public var filterEnabled: Bool
        public var reachable: Bool?
        public var snapshot: FilterSnapshot?
        public var lastMessage: String

        public init(
            app: BundleVersion?, phase: ExtensionPhase, extensionVersion: BundleVersion?, filterConfigured: Bool?,
            filterEnabled: Bool, reachable: Bool?, snapshot: FilterSnapshot?, lastMessage: String
        ) {
            self.app = app
            self.phase = phase
            self.extensionVersion = extensionVersion
            self.filterConfigured = filterConfigured
            self.filterEnabled = filterEnabled
            self.reachable = reachable
            self.snapshot = snapshot
            self.lastMessage = lastMessage
        }
    }

    /// The short report has no free-form errors, network identifiers or usage.
    public static func summary(_ facts: Facts) -> String {
        var safe = facts
        if case .failed = safe.phase { safe.phase = .failed("unavailable") }
        return header(safe).joined(separator: "\n")
    }

    private static func header(_ facts: Facts) -> [String] {
        [
            "Leash \(facts.app?.description ?? "unknown version")",
            "Extension: \(describe(facts.phase))" + (facts.extensionVersion.map { ", version \($0)" } ?? ""),
            "Filter: \(facts.filterEnabled ? "on" : facts.filterConfigured.map { $0 ? "off" : "not set up" } ?? "unknown")",
            "Connection: \(facts.reachable.map { $0 ? "responding" : "not responding" } ?? "unknown")",
            "Counting: \(facts.snapshot?.counting.rawValue ?? "unknown")",
        ]
    }

    /// One line per state, then the last snapshot as JSON.
    public static func text(_ facts: Facts, home: String) -> String {
        let lines =
            header(facts) + [
                "Router: \(facts.snapshot?.network?.gatewayMAC ?? "none")",
                "Last message: \(facts.lastMessage)",
                "Snapshot:" + (facts.snapshot.flatMap(json).map { "\n" + $0 } ?? " none"),
            ]
        let text = lines.joined(separator: "\n")
        // A bare "/" would turn every path into ~.
        return home.count > 1 ? text.replacingOccurrences(of: home, with: "~") : text
    }

    private static func describe(_ phase: ExtensionPhase) -> String {
        switch phase {
        case .unknown: "unknown"
        case .checkFailed: "extension check failed"
        case .notInstalled: "not installed"
        case .installing: "installing"
        case .needsRestart: "needs a restart"
        case .wrongFolder: "outside Applications"
        case .active: "active"
        case .waitingForApproval(let since): "waiting for approval since \(since.formatted(.iso8601))"
        case .failed(let details): "failed: \(details)"
        }
    }

    private static func json(_ snapshot: FilterSnapshot) -> String? {
        let encoder = JSONEncoder.leash
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted, .withoutEscapingSlashes]
        return (try? encoder.encode(snapshot)).map { String(decoding: $0, as: UTF8.self) }
    }
}
