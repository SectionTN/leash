import Foundation

/// The configuration the app keeps on disk, so it outlives a relaunch.
public struct ConfigurationFile: Sendable {
    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    /// A missing file is a fresh start. A file that can't be read or decoded throws.
    public func load() throws -> FilterConfiguration {
        guard FileManager.default.fileExists(atPath: url.path) else { return .empty }
        return try JSONDecoder.leash.decode(FilterConfiguration.self, from: Data(contentsOf: url))
    }

    public func save(_ configuration: FilterConfiguration) throws {
        try JSONEncoder.leash.encode(configuration).write(to: url, options: .atomic)
    }

    /// Moves an unreadable file aside, so the next save can't overwrite what it held.
    public func setAside(at date: Date = Date()) throws -> URL {
        let name = "\(url.deletingPathExtension().lastPathComponent)-unreadable-\(Int(date.timeIntervalSince1970)).json"
        let aside = url.deletingLastPathComponent().appendingPathComponent(name)
        try FileManager.default.moveItem(at: url, to: aside)
        return aside
    }
}
