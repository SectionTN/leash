import AppKit
import LeashCore

enum RunningApps {
    private struct Paths: Hashable, Sendable {
        let bundle: URL
        let executable: URL
    }

    @MainActor static func open() async -> [OpenApp] {
        #if DEBUG
            if Demo.isOn {
                return [OpenApp(key: .named("Mail"), name: "Mail"), OpenApp(key: .named("Safari"), name: "Safari")]
            }
        #endif
        let paths = NSWorkspace.shared.runningApplications.compactMap { app -> Paths? in
            guard app.activationPolicy == .regular || app.activationPolicy == .accessory,
                app != .current, app.bundleIdentifier != LeashIDs.appBundleID,
                let bundle = app.bundleURL, let executable = app.executableURL
            else { return nil }
            return Paths(bundle: bundle, executable: executable)
        }
        let keys = await identify(Set(paths))
        guard !Task.isCancelled else { return [] }
        return keys.map { OpenApp(key: $0, name: AppPresentation.of($0).name) }
    }

    @concurrent private static func identify(_ paths: Set<Paths>) async -> Set<AppKey> {
        // FileManager's home directory inside the sandbox points to the container.
        guard let directory = getpwuid(getuid())?.pointee.pw_dir else { return [] }
        let home = String(cString: directory)
        let volume = SystemVolume(
            firmlinks: (try? String(contentsOfFile: "/usr/share/firmlinks", encoding: .utf8)) ?? "")
        var keys: Set<AppKey> = []
        for path in paths {
            guard !Task.isCancelled else { return [] }
            let signature = CodeSigning.openAppSignature(ofAppAt: path.bundle)
            var outer: OpenAppSignature?
            if let bundle = outermostAppBundle(of: path.executable.path), bundle != path.bundle.path {
                outer = CodeSigning.openAppSignature(ofAppAt: URL(fileURLWithPath: bundle))
            }
            if let key = OpenApp.key(
                bundlePath: path.bundle.path, executablePath: path.executable.path, signature: signature,
                outerSignature: outer, homeFolder: home, volume: volume)
            {
                keys.insert(key)
            }
        }
        keys.remove(.identifier(LeashIDs.appBundleID))
        keys.remove(.named("Leash"))
        if let team = CodeSigning.ownTeamIdentifier() {
            keys.remove(.signed(team: team, identifier: LeashIDs.appBundleID))
        }
        return keys
    }
}
