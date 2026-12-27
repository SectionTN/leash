/// Who signed a process's code.
public enum Signer: Hashable, Codable, Sendable {
    case apple
    case team(String)
    case adHoc, unsigned
    /// The sandbox blocked reading the signature, so the identifier came from the kernel.
    case unverified
}

/// A bundle's signing identifier and who signed it, read from a valid code signature.
public struct BundleSignature: Hashable, Sendable {
    public let signer: Signer
    public let identifier: String

    public init(signer: Signer, identifier: String) {
        self.signer = signer
        self.identifier = identifier
    }
}

/// What the extension learns about the process behind a flow, from its audit token and code signature.
public struct ProcessSnapshot: Hashable, Sendable {
    public let executablePath: String
    public let signer: Signer
    public let signingIdentifier: String?
    /// The outermost app the executable lives in, nil when it has no valid signature.
    public let outerBundle: BundleSignature?

    public init(executablePath: String, signer: Signer, signingIdentifier: String?, outerBundle: BundleSignature?) {
        self.executablePath = executablePath
        self.signer = signer
        self.signingIdentifier = signingIdentifier
        self.outerBundle = outerBundle
    }
}

/// The identity rules and usage attach to. Apple code uses the team `"apple"`.
public enum AppKey: Hashable, Codable, Sendable {
    case signed(team: String, identifier: String)
    /// A reverse-DNS signing identifier from the kernel, with no team to back it.
    case identifier(String)
    case named(String)
    case simulator
    /// Bytes that never linked to an app.
    case other
}

public func appKey(for process: ProcessSnapshot) -> AppKey {
    let path = process.executablePath
    if path.contains("/Library/Developer/CoreSimulator/") || path.contains(".simruntime/") {
        return .simulator
    }
    // Apple binaries can be copied into any bundle, so Apple code keeps its own identifier.
    let outer = process.outerBundle.flatMap {
        $0.signer == process.signer && process.signer != .apple ? $0.identifier : nil
    }
    let identifier = outer ?? process.signingIdentifier
    switch (process.signer, identifier) {
    case (.apple, let identifier?):
        return .signed(team: "apple", identifier: identifier)
    case (.team(let team), let identifier?):
        return .signed(team: team, identifier: identifier)
    case (.unverified, let identifier?) where isReverseDNS(identifier) && outermostAppBundle(of: path) == nil:
        return .identifier(identifier)
    default:
        if let bundle = outermostAppBundle(of: path) {
            return .named(String(lastComponent(of: bundle).dropLast(".app".count)))
        }
        return .named(lastComponent(of: path))
    }
}

/// The path up to the first component that ends in `.app`, or nil when there is none.
public func outermostAppBundle(of path: String) -> String? {
    var components: [Substring] = []
    for component in path.split(separator: "/", omittingEmptySubsequences: false) {
        components.append(component)
        if component.count > ".app".count && component.hasSuffix(".app") {
            return components.joined(separator: "/")
        }
    }
    return nil
}

/// The path with Homebrew's version folders removed: `/opt/homebrew/Cellar/curl/8.23.0/bin/curl` becomes `brew: curl`.
public func displayPath(_ path: String) -> String {
    for prefix in ["/opt/homebrew/", "/usr/local/"] where path.hasPrefix(prefix) {
        let parts = path.dropFirst(prefix.count).split(separator: "/", omittingEmptySubsequences: false)
        if parts.count >= 3, ["Cellar", "Caskroom", "opt"].contains(parts[0]), !parts[1].isEmpty {
            return "brew: \(parts[1])"
        }
    }
    return path
}

public enum AppleBasics {
    /// DNS, certificate checks, push and time. Only Apple's signature counts, never a bare identifier.
    public static let essentials: Set<AppKey> = Set(
        ["com.apple.mDNSResponder", "com.apple.trustd", "com.apple.apsd", "com.apple.timed"].map {
            AppKey.signed(team: "apple", identifier: $0)
        })
}

public enum LeashItself {
    public static let identifier = "me.sectiontn.leash"

    /// Leash as signed by `team`, the team that signed this copy. Nil without a team, so no app is treated as Leash.
    public static func key(team: String?) -> AppKey? {
        team.map { .signed(team: $0, identifier: identifier) }
    }
}

/// At least three non-empty dot-separated parts, the first in lowercase ASCII letters: `com.anthropic.claude-code`, not `a.out`.
private func isReverseDNS(_ identifier: String) -> Bool {
    let parts = identifier.split(separator: ".", omittingEmptySubsequences: false)
    guard parts.count >= 3, parts.allSatisfy({ !$0.isEmpty }) else { return false }
    return parts[0].utf8.allSatisfy { (UInt8(ascii: "a")...UInt8(ascii: "z")).contains($0) }
}

private func lastComponent(of path: String) -> String {
    path.split(separator: "/").last.map(String.init) ?? path
}

extension AppKey {
    /// A name to show when no app bundle gives a better one: the last part of an identifier, or the name itself.
    public var shortName: String {
        switch self {
        case .signed(_, let identifier), .identifier(let identifier):
            identifier.split(separator: ".").last.map(String.init) ?? identifier
        case .named(let name): name
        case .simulator: "iOS Simulator"
        case .other: "Other"
        }
    }
}
