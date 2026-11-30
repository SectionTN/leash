/// The read-only volume that only Apple's updates write. Firmlinks lead from it to the writable data volume.
public struct SystemVolume: Sendable {
    private static let roots: Set<String> = ["system", "usr", "bin", "sbin"]
    /// `/System/Volumes` holds the other volumes' mount points. The rest is `/usr/share/firmlinks` on macOS 27.2.
    private static let knownLinks = [
        "/System/Volumes", "/System/Library/Caches", "/System/Library/Assets", "/System/Library/PreinstalledAssets",
        "/System/Library/AssetsV2", "/System/Library/PreinstalledAssetsV2",
        "/System/Library/CoreServices/CoreTypes.bundle/Contents/Library", "/System/Library/Speech", "/usr/local",
        "/usr/libexec/cups", "/usr/share/snmp",
    ]
    private let links: [[String]]

    /// `firmlinks` is the text of `/usr/share/firmlinks`. Its links add to the known ones.
    public init(firmlinks: String = "") {
        let listed = firmlinks.split(whereSeparator: \.isNewline).compactMap {
            $0.split(whereSeparator: \.isWhitespace).first.map(String.init)
        }
        links = (Self.knownLinks + listed).compactMap(Self.components)
    }

    public func isSealed(_ path: String) -> Bool {
        guard let parts = Self.components(path), parts.count > 1, Self.roots.contains(parts[0]) else { return false }
        return !links.contains { parts.starts(with: $0) }
    }

    /// The lowercased components of an absolute path, nil when one is empty, `.` or `..`.
    private static func components(_ path: String) -> [String]? {
        guard path.hasPrefix("/") else { return nil }
        let parts = path.dropFirst().split(separator: "/", omittingEmptySubsequences: false).map { $0.lowercased() }
        guard parts.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }) else { return nil }
        return parts
    }
}

extension ProcessSnapshot {
    /// Apple when the code passes `anchor apple`. When the sandbox blocked that check (nil), the sealed volume decides.
    public static func kernel(
        path: String, signingIdentifier: String?, signedByApple: Bool?, volume: SystemVolume
    ) -> ProcessSnapshot {
        let apple = signingIdentifier != nil && (signedByApple ?? volume.isSealed(path))
        return ProcessSnapshot(
            executablePath: path, signer: apple ? .apple : .unverified, signingIdentifier: signingIdentifier,
            outerBundle: nil)
    }
}
