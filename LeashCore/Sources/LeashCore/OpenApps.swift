import Foundation

/// An open app setup can allow, under the key the extension gives its flows.
public struct OpenApp: Hashable, Sendable {
    public let key: AppKey
    public let name: String

    public init(key: AppKey, name: String) {
        self.key = key
        self.name = name
    }
}

/// What the app read off a bundle: no identifier is unsigned, then the ad hoc flag, Apple, the team, else ad hoc.
public enum OpenAppSignature: Equatable, Sendable {
    case read(Signer, identifier: String?)
    /// The sandbox refused the read. The identifier is the bundle's own.
    case unreadable(identifier: String?)
}

extension OpenApp {
    /// The key the extension gives the app's flows, nil when unknown. `homeFolder` is the user's, not the container's.
    public static func key(
        bundlePath: String, executablePath: String, signature: OpenAppSignature,
        outerSignature: OpenAppSignature? = nil, homeFolder: String, volume: SystemVolume
    ) -> AppKey? {
        // The extension's sandbox can't read the home folder, so it keys those apps from the kernel's view.
        if isInside(executablePath, folder: homeFolder) {
            return appKey(
                for: .kernel(
                    path: executablePath, signingIdentifier: signature.identifier, signedByApple: nil, volume: volume))
        }
        guard case .read(let signer, let identifier) = signature else { return nil }
        let outer: BundleSignature?
        if let outermost = outermostAppBundle(of: executablePath), outermost != withoutTrailingSlash(bundlePath) {
            // A team's app inside another app takes the outer app's identifier when the same team signed it.
            if case .team = signer {
                guard case .read? = outerSignature else { return nil }
            }
            outer = outerSignature?.validatedBundle
        } else {
            outer = signature.validatedBundle
        }
        return appKey(
            for: ProcessSnapshot(
                executablePath: executablePath, signer: signer, signingIdentifier: identifier, outerBundle: outer))
    }

    private static func isInside(_ path: String, folder: String) -> Bool {
        let folder = withoutTrailingSlash(folder) + "/"
        return folder.count > 1 && path.hasPrefix(folder)
    }

    private static func withoutTrailingSlash(_ path: String) -> String {
        path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
    }
}

extension OpenAppSignature {
    var identifier: String? {
        switch self {
        case .read(_, let identifier), .unreadable(let identifier): identifier
        }
    }

    /// The bundle as the extension validates an outer app: only a team's signature counts.
    var validatedBundle: BundleSignature? {
        guard case .read(.team(let team), let identifier?) = self else { return nil }
        return BundleSignature(signer: .team(team), identifier: identifier)
    }
}

public enum OpenApps {
    /// The open apps setup offers: one per key, none with a rule on the plan or excluded, in name order.
    public static func candidates(
        _ apps: [OpenApp], rules: [AppKey: AppRule], excluding: Set<AppKey>, leash: AppKey?
    ) -> [OpenApp] {
        var seen = excluding.union([.other, .simulator])
        let offered = apps.filter {
            effectiveRule(for: $0.key, in: rules, leash: leash) == nil && seen.insert($0.key).inserted
        }
        return offered.sorted { first, second in
            switch first.name.localizedStandardCompare(second.name) {
            case .orderedAscending: true
            case .orderedDescending: false
            // Two apps can share a name, so the key settles their order.
            case .orderedSame: String(describing: first.key) < String(describing: second.key)
            }
        }
    }
}

extension Wording {
    /// "Allow 2 Apps", the button that allows the apps switched on, or "Allow Apps" with none.
    public func allowApps(_ count: Int) -> String {
        switch count {
        case ...0: "Allow Apps"
        case 1: "Allow 1 App"
        default: "Allow \(count) Apps"
        }
    }

    /// The line under "Choose what can use data", naming the plan the apps would be allowed on.
    public func chooseAppsBody(planName: String) -> String {
        "These apps are open now. Everything else stays blocked on \(planName) until you allow it from the menu bar."
    }
}
