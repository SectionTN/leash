import Foundation

/// One live row of the Setup settings: what it checks, what it found, and the button beside it.
public struct SetupCheck: Equatable, Sendable {
    public enum Health: Equatable, Sendable {
        case ok, checking, problem, unknown
    }

    /// A row with a problem offers its fix. A healthy row may offer a way to undo or redo it.
    public enum Action: Hashable, Sendable {
        case reinstall, install, installAgain, openSystemSettings, showInFinder, turnOn, turnOff
        case retryExtensionCheck, retryCounting, retryConnection

        public var accessibilityLabel: String {
            switch self {
            case .installAgain: "Try installing Leash again"
            case .retryExtensionCheck: "Check the Leash extension again"
            case .retryCounting: "Try packet counting again"
            case .retryConnection: "Try connecting to Leash again"
            default: title
            }
        }

        public var title: String {
            switch self {
            case .reinstall: "Reinstall"
            case .install: "Install"
            case .installAgain, .retryExtensionCheck, .retryCounting, .retryConnection: "Try Again"
            case .openSystemSettings: "Open System Settings"
            case .showInFinder: "Show in Finder"
            case .turnOn: "Turn On Leash"
            case .turnOff: "Turn Off Leash"
            }
        }
    }

    public var title: String
    public var detail: String
    public var health: Health
    public var action: Action?
    public private(set) var secondaryAction: Action?

    public init(title: String, detail: String, health: Health, action: Action?) {
        self.title = title
        self.detail = detail
        self.health = health
        self.action = action
    }

    /// "Leash in System Settings: On, version 1.0", so VoiceOver doesn't read the dot.
    public var accessibilityLabel: String {
        "\(title): \(detail.replacingOccurrences(of: " · ", with: ", "))"
    }
}

extension SetupCheck {
    /// Whether macOS runs Leash's extension, in the words of the setup window. An update only shows while it is on.
    public static func installation(
        _ phase: ExtensionPhase, version: BundleVersion?, update: ExtensionUpdateState? = nil
    ) -> SetupCheck {
        let on = version.map { "On · version \($0)" } ?? "On"
        let (detail, health, action): (String, Health, Action?) =
            switch (phase, update) {
            case (.active, .updating(let next)?): ("Updating to version \(next)…", .checking, nil)
            case (.active, .waitingForApproval?):
                ("\(on) · update waiting in System Settings", .problem, .openSystemSettings)
            case (.active, .needsRestart?): ("\(on) · restart to finish the update", .problem, nil)
            case (.active, .failed?): ("\(on) · update didn't install", .problem, .installAgain)
            case (.active, .wrongFolder?): ("\(on) · move this copy to Applications to update", .problem, .showInFinder)
            case (.active, .newerInstalled?): ("\(on), newer than this copy of Leash", .ok, nil)
            case (.active, nil): (on, .ok, .reinstall)
            case (.unknown, _): ("Checking…", .checking, nil)
            case (.checkFailed, _): ("Couldn't check the extension", .problem, .retryExtensionCheck)
            case (.installing, _): ("Installing…", .checking, nil)
            case (.notInstalled, _): ("Not turned on", .problem, .install)
            case (.waitingForApproval, _): ("Waiting for you in System Settings", .problem, .openSystemSettings)
            case (.needsRestart, _): ("Restart to finish", .problem, nil)
            case (.wrongFolder, _): ("Move Leash to Applications", .problem, .showInFinder)
            case (.failed, _): ("macOS didn't turn Leash on", .problem, .installAgain)
            }
        var row = SetupCheck(title: "Leash in System Settings", detail: detail, health: health, action: action)
        if phase == .checkFailed { row.secondaryAction = .install }
        return row
    }

    /// The content filter. It can only be turned on once the extension is, as in setup.
    public static func filter(configured: Bool?, enabled: Bool, extensionActive: Bool?, reachable: Bool?) -> SetupCheck
    {
        let title = "Counting and blocking"
        if enabled {
            if extensionActive == false || reachable == false {
                return SetupCheck(
                    title: title, detail: "On, but Leash isn't responding", health: .problem, action: .turnOff)
            }
            if configured != true || extensionActive == nil || reachable == nil {
                return SetupCheck(title: title, detail: "Checking…", health: .checking, action: .turnOff)
            }
            return SetupCheck(title: title, detail: "On", health: .ok, action: .turnOff)
        }
        if configured == nil { return SetupCheck(title: title, detail: "Checking…", health: .checking, action: nil) }
        return SetupCheck(
            title: title, detail: "Off", health: .problem, action: extensionActive == true ? .turnOn : nil)
    }

    /// Where the counts come from. Off a plan nothing is counted, and that is how Leash works.
    public static func counting(_ snapshot: FilterSnapshot?, reachable: Bool?) -> SetupCheck {
        let title = "Counting"
        if reachable == false {
            return SetupCheck(title: title, detail: "Unknown until Leash responds", health: .unknown, action: nil)
        }
        guard reachable == true, let snapshot else {
            return SetupCheck(title: title, detail: "Checking…", health: .checking, action: nil)
        }
        return switch snapshot.counting {
        case .packets: SetupCheck(title: title, detail: "Exact", health: .ok, action: nil)
        case .statistics:
            SetupCheck(title: title, detail: "Some usage may be missing", health: .problem, action: .retryCounting)
        case .off:
            SetupCheck(
                title: title, detail: snapshot.planID == nil ? "Only on a data plan's network" : "Paused",
                health: .ok, action: nil)
        }
    }

    /// Try Again is offered only while the extension is on, since it can't answer otherwise.
    public static func connection(reachable: Bool?, extensionActive: Bool?) -> SetupCheck {
        let title = "Connection"
        return switch reachable {
        case true?: SetupCheck(title: title, detail: "Leash is responding", health: .ok, action: nil)
        case false?:
            SetupCheck(
                title: title, detail: "Leash stopped responding", health: .problem,
                action: extensionActive == true ? .retryConnection : nil)
        case nil: SetupCheck(title: title, detail: "Checking…", health: .checking, action: nil)
        }
    }
}
