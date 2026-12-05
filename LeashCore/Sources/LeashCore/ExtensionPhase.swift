import Foundation

/// Where the system extension stands, as macOS last reported it.
public enum ExtensionPhase: Equatable, Sendable {
    case unknown, notInstalled, installing, needsRestart, wrongFolder, active
    case waitingForApproval(since: Date)
    case failed(String)
}

/// A bundle's marketing version and build number.
public struct BundleVersion: Equatable, Sendable, CustomStringConvertible {
    public var short: String
    public var build: String

    public init(short: String, build: String) {
        self.short = short
        self.build = build
    }

    /// Nil when the bundle's Info.plist lacks either value.
    public init?(info: [String: Any]?) {
        guard let short = info?["CFBundleShortVersionString"] as? String,
            let build = info?["CFBundleVersion"] as? String
        else { return nil }
        self.init(short: short, build: build)
    }

    /// "1.0 (42)"
    public var description: String { "\(short) (\(build))" }
}
