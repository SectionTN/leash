/// A permission change can disable the switch without erasing an unfinished choice.
public enum SetupNotifications: Equatable, Sendable {
    case undecided, denied
    case allowed(enabled: Bool)

    public func selection(_ choice: Bool?, firstSetup: Bool) -> Bool {
        switch self {
        case .undecided: choice ?? firstSetup
        case .denied: false
        case .allowed(let enabled): choice ?? enabled
        }
    }
}

public struct NotificationPreferences: Equatable, Sendable {
    public private(set) var saved: [String: Bool]

    public init(saved: [String: Bool]) {
        self.saved = saved
    }

    private var choices: Set<MomentKind> {
        Set(MomentKind.allCases.filter { saved[$0.rawValue] ?? $0.isOnByDefault })
    }

    public var enabled: Set<MomentKind> { saved["muted"] == true ? [] : choices }

    public var notify: Bool {
        get { !enabled.isEmpty }
        set {
            saved["muted"] = !newValue
            if newValue && choices.isEmpty { saved = [:] }
        }
    }

    public mutating func set(_ kind: MomentKind, on: Bool) {
        if on && saved["muted"] == true {
            saved = Dictionary(uniqueKeysWithValues: MomentKind.allCases.map { ($0.rawValue, false) })
        }
        saved[kind.rawValue] = on
    }
}
