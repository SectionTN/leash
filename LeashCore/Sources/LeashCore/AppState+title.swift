extension AppState {
    /// The name a person sees in menus. The raw value stays the stored one.
    public var title: String {
        switch self {
        case .allowed: "Allowed"
        case .essential: "Always Allowed"
        case .blocked: "Blocked"
        }
    }
}
