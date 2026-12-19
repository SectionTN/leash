import Foundation
import Testing

@testable import LeashCore

struct OpenAppsTests {
    let home = "/Users/me"
    let volume = SystemVolume(firmlinks: "")
    let w = Wording(locale: Locale(identifier: "en_GB"), timeZone: TimeZone(identifier: "UTC")!)

    func key(
        _ bundle: String, _ executable: String, _ signature: OpenAppSignature, outer: OpenAppSignature? = nil,
        home: String? = nil
    ) -> AppKey? {
        OpenApp.key(
            bundlePath: bundle, executablePath: "\(bundle)/Contents/MacOS/\(executable)", signature: signature,
            outerSignature: outer, homeFolder: home ?? self.home, volume: volume)
    }

    @Test func openAppsGetTheKeysTheExtensionGivesTheirFlows() {
        #expect(
            key("/Applications/Safari.app", "Safari", .read(.apple, identifier: "com.apple.Safari"))
                == .signed(team: "apple", identifier: "com.apple.Safari"))
        #expect(
            key("/Applications/Slack.app", "Slack", .read(.team("BQR82RBBHL"), identifier: "com.tinyspeck.slackmacgap"))
                == .signed(team: "BQR82RBBHL", identifier: "com.tinyspeck.slackmacgap"))
        #expect(key("/Users/me/Applications/Tool.app", "tool", .read(.adHoc, identifier: "tool")) == .named("Tool"))
        #expect(
            key("/Users/me/Applications/Tool.app", "tool", .unreadable(identifier: "com.example.tool"))
                == .named("Tool"))
        #expect(key("/Applications/Locked.app", "Locked", .unreadable(identifier: "com.example.locked")) == nil)
    }

    @Test func appsTheExtensionCannotSignInTheHomeFolderAreKnownByTheirBundleName() {
        let dia = OpenAppSignature.read(.team("Q6L2SF6YDW"), identifier: "company.thebrowser.dia")
        #expect(key("/Users/me/Applications/Dia.app", "Dia", dia) == .named("Dia"))
        #expect(key("/Users/me/Applications/Dia.app", "Dia", dia, home: "/Users/me/") == .named("Dia"))
        #expect(
            key("/Users/meg/Applications/Dia.app", "Dia", dia)
                == .signed(team: "Q6L2SF6YDW", identifier: "company.thebrowser.dia"))
        #expect(key("/Users/me/Applications/Raw.app", "raw", .read(.unsigned, identifier: nil)) == .named("Raw"))
        #expect(key("/Users/me/Applications/Raw.app", "raw", .unreadable(identifier: nil)) == .named("Raw"))
    }

    @Test func unsignedAndAdHocAppsAreKnownByTheirBundleName() {
        #expect(key("/Applications/Raw.app", "raw", .read(.unsigned, identifier: nil)) == .named("Raw"))
        #expect(key("/Applications/My Tool.app", "tool", .read(.adHoc, identifier: "tool-5555")) == .named("My Tool"))
    }

    @Test func anAppInsideAnotherTakesTheOuterAppsKeyWhenTheSameTeamSignsBoth() {
        let simulator = "/Applications/Xcode.app/Contents/Developer/Applications/Simulator.app"
        let inner = OpenAppSignature.read(.team("59GAB85EFG"), identifier: "com.apple.iphonesimulator")
        let xcode = OpenAppSignature.read(.team("59GAB85EFG"), identifier: "com.apple.dt.Xcode")
        #expect(
            key(simulator, "Simulator", inner, outer: xcode)
                == .signed(team: "59GAB85EFG", identifier: "com.apple.dt.Xcode"))
        let vendor = OpenAppSignature.read(.team("VENDOR1234"), identifier: "com.vendor.plugin")
        #expect(
            key("/Applications/Main.app/Contents/Plugin.app", "Plugin", vendor, outer: xcode)
                == .signed(team: "VENDOR1234", identifier: "com.vendor.plugin"))
        #expect(
            key(simulator, "Simulator", inner, outer: .read(.adHoc, identifier: "com.apple.dt.Xcode"))
                == .signed(team: "59GAB85EFG", identifier: "com.apple.iphonesimulator"))
    }

    @Test func anAppInsideAnotherHasNoKeyWhileTheOuterAppsSignerIsUnknown() {
        let helper = "/Applications/Docker.app/Contents/MacOS/Docker Desktop.app"
        let inner = OpenAppSignature.read(.team("9BNSXJN65R"), identifier: "com.electron.dockerdesktop")
        #expect(key(helper, "Docker Desktop", inner) == nil)
        #expect(key(helper, "Docker Desktop", inner, outer: .unreadable(identifier: "com.docker.docker")) == nil)
    }

    @Test func appleAppsAndUnsignedAppsInsideAnotherNeedNoOuterSigner() {
        let simulator = "/Applications/Xcode.app/Contents/Developer/Applications/Simulator.app"
        #expect(
            key(simulator, "Simulator", .read(.apple, identifier: "com.apple.iphonesimulator"))
                == .signed(team: "apple", identifier: "com.apple.iphonesimulator"))
        #expect(
            key("/Applications/Main.app/Contents/Helper.app", "helper", .read(.adHoc, identifier: "helper"))
                == .named("Main"))
    }

    @Test func aTrailingSlashOnTheBundleStillMakesItItsOwnOuterApp() {
        let slack = OpenApp.key(
            bundlePath: "/Applications/Slack.app/", executablePath: "/Applications/Slack.app/Contents/MacOS/Slack",
            signature: .read(.team("BQR82RBBHL"), identifier: "com.tinyspeck.slackmacgap"), homeFolder: home,
            volume: volume)
        #expect(slack == .signed(team: "BQR82RBBHL", identifier: "com.tinyspeck.slackmacgap"))
    }

    @Test func candidatesAreNewOpenAppsInNameOrder() {
        let mail = OpenApp(key: .signed(team: "apple", identifier: "com.apple.mail"), name: "Mail")
        let dia = OpenApp(key: .signed(team: "Q6L2SF6YDW", identifier: "company.thebrowser.dia"), name: "dia")
        let safari = OpenApp(key: .signed(team: "apple", identifier: "com.apple.Safari"), name: "Safari")
        let leash = OpenApp(key: .signed(team: "ABCDE12345", identifier: "me.sectiontn.leash"), name: "Leash")
        let shown = OpenApps.candidates(
            [mail, safari, dia, mail, leash], rules: [safari.key: AppRule(state: .allowed)], excluding: [leash.key],
            leash: nil)
        #expect(shown == [dia, mail])
    }

    @Test func candidatesLeaveOutTheBasicsOtherAndTheSimulator() {
        let dns = OpenApp(key: .signed(team: "apple", identifier: "com.apple.mDNSResponder"), name: "mDNSResponder")
        let other = OpenApp(key: .other, name: "Other")
        let simulator = OpenApp(key: .simulator, name: "iOS Simulator")
        let tool = OpenApp(key: .named("Tool"), name: "Tool")
        #expect(OpenApps.candidates([dns, other, simulator, tool], rules: [:], excluding: [], leash: nil) == [tool])
    }

    @Test func candidatesSharingANameKeepOneOrder() {
        let named = OpenApp(key: .named("Notes"), name: "Notes")
        let signed = OpenApp(key: .signed(team: "apple", identifier: "com.apple.Notes"), name: "Notes")
        let twin = OpenApp(key: .signed(team: "apple", identifier: "com.apple.Notes"), name: "Apple Notes")
        #expect(OpenApps.candidates([signed, named, twin], rules: [:], excluding: [], leash: nil) == [named, signed])
        #expect(OpenApps.candidates([named, signed], rules: [:], excluding: [], leash: nil) == [named, signed])
    }

    @Test func setupLeavesRulesChangedInAnotherWindowAlone() {
        let sample = SampleDay()
        var configuration = sample.configuration
        let first = AppKey.named("Editor")
        let second = AppKey.named("Player")
        let picked: Set<AppKey> = [first, second]
        configuration.setState(.blocked, for: [second], plan: sample.planID)
        #expect(configuration.newlyChosen(picked, plan: sample.planID, leash: nil) == [first])
        configuration.removePlan(sample.planID)
        #expect(configuration.newlyChosen(picked, plan: sample.planID, leash: nil).isEmpty)
    }

    @Test func setupNeverOffersOrAllowsLeash() {
        let sample = SampleDay()
        let leash = OpenApp(key: sample.leash, name: "Leash")
        #expect(OpenApps.candidates([leash], rules: [:], excluding: [], leash: sample.leash).isEmpty)
        #expect(sample.configuration.newlyChosen([sample.leash], plan: sample.planID, leash: sample.leash).isEmpty)
    }

    @Test func theButtonCountsTheChosenApps() {
        #expect(w.allowApps(0) == "Allow Apps")
        #expect(w.allowApps(1) == "Allow 1 App")
        #expect(w.allowApps(2) == "Allow 2 Apps")
        #expect(
            w.chooseAppsBody(planName: "iPhone hotspot")
                == "These apps are open now. Everything else stays blocked on iPhone hotspot until you allow it "
                + "from the menu bar.")
    }
}
