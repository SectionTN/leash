/// What happens to an app with no rule on a data plan, on every plan at once.
public enum NewAppPolicy: String, CaseIterable, Codable, Sendable {
    /// Dropped until the user allows it.
    case block
    /// Let through as an Allowed app: counted, and stopped when today's data runs out.
    case allowAndCount

    public var title: String {
        switch self {
        case .block: "Block Until I Choose"
        case .allowAndCount: "Allow and Count"
        }
    }

    /// Removing an app's rule returns it to this policy.
    public var resetRuleTitle: String {
        switch self {
        case .block: "Ask Me Again"
        case .allowAndCount: "Use Allow and Count"
        }
    }

    /// The line under the choice in Settings.
    public var caption: String {
        switch self {
        case .block: "A new app can't use data until you allow it."
        case .allowAndCount:
            "A new app can use data and shows in the list with what it used, until today's data runs out. "
                + "Switching back stops every app without a choice at once."
        }
    }

    /// The note under a new data plan's form.
    public var planNote: String {
        let basics = "What your Mac needs to stay online keeps working."
        switch self {
        case .block: return "New apps are blocked on this network until you allow them. " + basics
        case .allowAndCount: return "New apps can use data on this network and are counted. " + basics
        }
    }
}
