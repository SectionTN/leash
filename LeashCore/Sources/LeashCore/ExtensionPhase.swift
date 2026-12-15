import Foundation

/// Where the system extension stands, as macOS last reported it.
public enum ExtensionPhase: Equatable, Sendable {
    case unknown, checkFailed, notInstalled, installing, needsRestart, wrongFolder, active
    case waitingForApproval(since: Date)
    case failed(String)

    public var isActive: Bool? {
        switch self {
        case .unknown, .checkFailed: nil
        default: self == .active
        }
    }

    /// A missing or unconfirmed extension does not turn the system filter switch off.
    public func needsFilterRecovery(filterEnabled: Bool) -> Bool {
        filterEnabled && self != .active
    }

    public func afterCheckFailure(wrongFolder: Bool) -> Self {
        guard self == .unknown || self == .checkFailed else { return self }
        return wrongFolder ? .wrongFolder : .checkFailed
    }

    /// Multiple registrations during an upgrade cannot identify the running service.
    public func afterCheck(enabledCount: Int, waiting: Bool, now: Date) -> Self? {
        if enabledCount == 1 { return .active }
        guard enabledCount == 0 else { return nil }
        switch self {
        case .needsRestart, .wrongFolder, .failed: return self
        case .waitingForApproval where waiting: return self
        default: return waiting ? .waitingForApproval(since: now) : .notInstalled
        }
    }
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
