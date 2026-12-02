/// The main window's filter over a plan's apps.
public enum AppFilter: String, CaseIterable, Codable, Hashable, Sendable {
    case all, needsYou, allowed, alwaysAllowed, blocked

    public var title: String {
        switch self {
        case .all: "All"
        case .needsYou: "Needs You"
        case .allowed: "Allowed"
        case .alwaysAllowed: "Always Allowed"
        case .blocked: "Blocked"
        }
    }

    /// The state an app needs to pass, for the filters that are a state.
    var state: AppState? {
        switch self {
        case .allowed: .allowed
        case .alwaysAllowed: .essential
        case .blocked: .blocked
        case .all, .needsYou: nil
        }
    }
}
