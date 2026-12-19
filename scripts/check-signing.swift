import Foundation

// Read build settings and optional development profiles without signing or installing either target.
typealias Plist = [String: Any]

func fail(_ detail: String) -> Never {
    FileHandle.standardError.write(Data("Leash signing check failed. \(detail)\n".utf8))
    exit(1)
}

func output(_ executable: String, _ arguments: [String]) throws -> Data {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: executable)
    process.arguments = arguments
    let pipe = Pipe()
    process.standardOutput = pipe
    try process.run()
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else { fail("Could not read \(arguments.first ?? executable).") }
    return data
}

func plist(_ data: Data) throws -> Plist {
    guard let values = try PropertyListSerialization.propertyList(from: data, format: nil) as? Plist else {
        fail("Expected a property list dictionary.")
    }
    return values
}

let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let appID = "me.sectiontn.leash"
let filterID = "\(appID).filter"
let group = "$(TeamIdentifierPrefix)\(appID)"
let network = "com.apple.developer.networking.networkextension"
let install = "com.apple.developer.system-extension.install"
let files = "com.apple.security.files.user-selected.read-write"
let teamKey = "com.apple.developer.team-identifier"
let appKey = "com.apple.application-identifier"

func checkSource() throws -> String {
    var teams = Set<String>()
    for configuration in ["Debug", "Release", "Debug-Direct", "Release-Direct"] {
        let data = try output(
            "/usr/bin/xcodebuild",
            [
                "-project", root.appendingPathComponent("Leash.xcodeproj").path, "-alltargets",
                "-configuration", configuration, "-showBuildSettings", "-json", "CODE_SIGNING_ALLOWED=NO",
            ])
        guard let settings = try JSONSerialization.jsonObject(with: data) as? [Plist] else {
            fail("Could not read \(configuration) build settings.")
        }
        for (target, id) in [("Leash", appID), ("LeashFilter", filterID)] {
            let matches = settings.filter { $0["target"] as? String == target }
            guard !matches.isEmpty else { fail("Missing target \(target).") }
            for entry in matches {
                guard let build = entry["buildSettings"] as? Plist,
                    build["PRODUCT_BUNDLE_IDENTIFIER"] as? String == id,
                    build["CODE_SIGN_ENTITLEMENTS"] as? String == "Config/\(target).entitlements",
                    target == "Leash" || build["INFOPLIST_FILE"] as? String == "Config/LeashFilter-Info.plist"
                else { fail("Check the \(configuration) settings for \(target).") }
                teams.insert(build["DEVELOPMENT_TEAM"] as? String ?? "")
            }
        }
    }
    guard teams.count == 1, let team = teams.first else { fail("The targets or configurations use different teams.") }

    for target in ["Leash", "LeashFilter"] {
        let file = root.appendingPathComponent("Config/\(target).entitlements")
        let values = try plist(Data(contentsOf: file))
        guard values[teamKey] == nil, values[appKey] == nil else {
            fail("Remove the team and application identifiers from \(target).entitlements. Signing adds them.")
        }
        guard values["com.apple.security.app-sandbox"] as? Bool == true,
            values[network] as? [String] == ["content-filter-provider"],
            values["com.apple.security.application-groups"] as? [String] == [group]
        else { fail("Check the sandbox, content filter and app group in \(target).entitlements.") }
        for key in [install, files] where (values[key] as? Bool ?? false) != (target == "Leash") {
            fail("Only the app should request \(key).")
        }
    }
    let info = try plist(Data(contentsOf: root.appendingPathComponent("Config/LeashFilter-Info.plist")))
    guard let provider = info["NetworkExtension"] as? Plist,
        provider["NEMachServiceName"] as? String
            == "$(TeamIdentifierPrefix)\(filterID).v$(MARKETING_VERSION).b$(CURRENT_PROJECT_VERSION)"
    else { fail("Check the team prefix and Mach service name in LeashFilter-Info.plist.") }
    return team
}

func checkProfiles(in directory: URL, configuredTeam: String) throws {
    var expectedTeam = configuredTeam
    var certificates: Set<Data>?
    for (name, id) in [("App", appID), ("Filter", filterID)] {
        let file = directory.appendingPathComponent("\(name).provisionprofile")
        let profile = try plist(output("/usr/bin/security", ["cms", "-D", "-i", file.path]))
        guard let expires = profile["ExpirationDate"] as? Date, expires > Date() else {
            fail("\(name) needs an unexpired provisioning profile.")
        }
        guard let team = (profile["TeamIdentifier"] as? [String])?.first, !team.isEmpty,
            expectedTeam.isEmpty || team == expectedTeam,
            let grants = profile["Entitlements"] as? Plist, grants[teamKey] as? String == team,
            grants[appKey] as? String == "\(team).\(id)"
        else { fail("Check the team and app identifier in the \(name) profile.") }
        expectedTeam = team
        guard (grants[network] as? [String])?.contains("content-filter-provider") == true,
            name != "App" || grants[install] as? Bool == true
        else { fail("Check the extension capabilities in the \(name) profile.") }
        let allowed = Set(profile["DeveloperCertificates"] as? [Data] ?? [])
        certificates = certificates?.intersection(allowed) ?? allowed
        print("\(name) profile expires \(expires.formatted(.iso8601)).")
    }
    guard certificates?.isEmpty == false else { fail("The profiles have no signing certificate in common.") }
    print("The profiles agree on the team and allow a common signing certificate.")
}

let args = CommandLine.arguments
guard args.count == 1 || (args.count == 3 && args[1] == "--profiles") else {
    fail("Run swift scripts/check-signing.swift [--profiles directory].")
}
do {
    let team = try checkSource()
    print("Both targets passed the settings and entitlements checks in all four configurations.")
    if team.isEmpty { print("No development team is set in this checkout.") }
    if args.count == 3 {
        try checkProfiles(in: URL(fileURLWithPath: args[2], isDirectory: true), configuredTeam: team)
    } else {
        print("Provisioning profiles were not checked.")
    }
    print("No signatures or keychain identities were checked.")
} catch {
    fail(error.localizedDescription)
}
