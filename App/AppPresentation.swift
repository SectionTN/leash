import AppKit
import LeashCore
import UniformTypeIdentifiers

/// How an app shows in the window: its own name and icon when an app on this Mac has the identifier.
struct AppPresentation {
    let name: String
    /// Who made it, or what kind of process it is, in words a person reads.
    let detail: String
    let icon: NSImage
    /// The name on the app's Developer ID certificate, for search.
    var developer: String? = nil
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
        if let plain = AppleBasics.plainName(app) {
            let icon = app == .other ? NSImage(named: NSImage.computerName) ?? appTile : toolTile
            return AppPresentation(name: plain, detail: app == .other ? "Data no app claimed" : "Apple", icon: icon)
        }
        switch app {
        case .signed(let team, let identifier):
            // Another team can reuse an app's identifier, so the installed app lends its look only once its signer matches.
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: identifier),
                CodeSigning.isSigned(appAt: url, identifier: identifier, team: team)
            {
                let developer = team == "apple" ? nil : CodeSigning.developerName(ofAppAt: url)
                return AppPresentation(
                    name: displayName(of: url), detail: team == "apple" ? "Apple" : developer ?? "Team \(team)",
                    icon: NSWorkspace.shared.icon(forFile: url.path), developer: developer)
            }
            // An Apple identifier with no app is a tool or a background task, anyone else's is likely an app.
            let looksLikeApp = team != "apple" && identifier.contains(".")
            return AppPresentation(
                name: app.shortName, detail: team == "apple" ? "Apple" : "Team \(team)",
                icon: looksLikeApp ? appTile : toolTile, missed: true)
        case .identifier:
            // No team backs this identifier, so it never borrows the name and icon of the app that owns it.
            return AppPresentation(name: app.shortName, detail: "Unknown developer", icon: toolTile)
        case .named(let name):
            return AppPresentation(name: name, detail: "Unknown developer", icon: toolTile)
        case .simulator:
            let simulator = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iphonesimulator")
            return AppPresentation(
                name: app.shortName, detail: "Every simulator process",
                icon: simulator.map { NSWorkspace.shared.icon(forFile: $0.path) } ?? appTile, missed: simulator == nil)
        case .other:
            return AppPresentation(
                name: app.shortName, detail: "Data no app claimed",
                icon: NSImage(named: NSImage.computerName) ?? appTile)
        }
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
