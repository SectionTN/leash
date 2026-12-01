import AppKit
import LeashCore

/// How an app shows in the window: its own name and icon when an app on this Mac has the identifier.
struct AppPresentation {
    let name: String
    let detail: String
    let icon: NSImage

    @MainActor private static var cache: [AppKey: AppPresentation] = [:]

    @MainActor static func of(_ app: AppKey) -> AppPresentation {
        if let hit = cache[app] { return hit }
        let made = make(app)
        cache[app] = made
        return made
    }

    @MainActor private static func make(_ app: AppKey) -> AppPresentation {
        switch app {
        case .signed(let team, let identifier):
            let signer = team == "apple" ? "Apple" : "Team \(team)"
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: identifier) else {
                return AppPresentation(
                    name: app.shortName, detail: "\(signer), \(identifier)", icon: symbol("gearshape"))
            }
            return AppPresentation(
                name: displayName(of: url), detail: signer, icon: NSWorkspace.shared.icon(forFile: url.path))
        case .identifier(let identifier):
            return AppPresentation(
                name: app.shortName, detail: identifier, icon: symbol("terminal"))
        case .named(let name):
            return AppPresentation(name: name, detail: "No developer signature", icon: symbol("terminal"))
        case .simulator:
            return AppPresentation(name: app.shortName, detail: "Every simulator process", icon: symbol("iphone"))
        case .other:
            return AppPresentation(
                name: app.shortName, detail: "Bytes no app claimed", icon: symbol("questionmark.circle"))
        }
    }

    /// The localized name the Finder shows, without the extension it adds when all extensions are shown.
    private static func displayName(of url: URL) -> String {
        let name = FileManager.default.displayName(atPath: url.path)
        return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
    }

    private static func symbol(_ name: String) -> NSImage {
        NSImage(systemSymbolName: name, accessibilityDescription: nil) ?? NSImage()
    }
}
