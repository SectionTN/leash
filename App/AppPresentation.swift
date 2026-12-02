import AppKit
import LeashCore
import UniformTypeIdentifiers

/// How an app shows in the window: its own name and icon when an app on this Mac has the identifier.
struct AppPresentation {
    let name: String
    let detail: String
    let icon: NSImage
    /// No app on this Mac had the identifier, so a later look may still find one.
    fileprivate var missed = false

    @MainActor private static var cache: [AppKey: (presentation: AppPresentation, made: Date)] = [:]
    /// How long a name found without its app stands before Leash looks again, so an app installed later gets its own.
    private static let retryMissAfter: TimeInterval = 60

    @MainActor static func of(_ app: AppKey) -> AppPresentation {
        if let hit = cache[app], !hit.presentation.missed || Date().timeIntervalSince(hit.made) < retryMissAfter {
            return hit.presentation
        }
        let made = make(app)
        cache[app] = (made, Date())
        return made
    }

    @MainActor private static func make(_ app: AppKey) -> AppPresentation {
        switch app {
        case .signed(let team, let identifier):
            let signer = team == "apple" ? "Apple" : "Team \(team)"
            if let found = installed(identifier, detail: signer) { return found }
            // An Apple identifier with no app is a tool or a background task, anyone else's is likely an app.
            let looksLikeApp = team != "apple" && identifier.contains(".")
            return AppPresentation(
                name: app.shortName, detail: "\(signer), \(identifier)", icon: looksLikeApp ? appTile : toolTile,
                missed: true)
        case .identifier(let identifier):
            // No team backs this identifier, so it never borrows the name and icon of the app that owns it.
            return AppPresentation(name: app.shortName, detail: identifier, icon: toolTile)
        case .named(let name):
            return AppPresentation(name: name, detail: "No developer signature", icon: toolTile)
        case .simulator:
            let simulator = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iphonesimulator")
            return AppPresentation(
                name: app.shortName, detail: "Every simulator process",
                icon: simulator.map { NSWorkspace.shared.icon(forFile: $0.path) } ?? appTile, missed: simulator == nil)
        case .other:
            return AppPresentation(
                name: app.shortName, detail: "Bytes no app claimed",
                icon: NSImage(named: NSImage.computerName) ?? appTile)
        }
    }

    /// The app on this Mac with the identifier, with the name and icon the Finder shows.
    @MainActor private static func installed(_ identifier: String, detail: String) -> AppPresentation? {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: identifier) else { return nil }
        return AppPresentation(
            name: displayName(of: url), detail: detail, icon: NSWorkspace.shared.icon(forFile: url.path))
    }

    /// The localized name the Finder shows, without the extension it adds when all extensions are shown.
    private static func displayName(of url: URL) -> String {
        let name = FileManager.default.displayName(atPath: url.path)
        return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
    }

    /// The Finder's icon for an app without one of its own.
    @MainActor private static let appTile = NSWorkspace.shared.icon(for: .applicationBundle)
    /// The Finder's icon for a command-line tool or a background process.
    @MainActor private static let toolTile = NSWorkspace.shared.icon(for: .unixExecutable)
}
