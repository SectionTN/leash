/// The menu bar icon for each status. The raw values name the template images in the app's asset catalog.
public enum MenuBarGlyph: String, Sendable {
    case needsAttention = "leash-needs-attention"
    case off = "leash-off"
    case idle = "leash-idle"
    case counting = "leash-counting"
    case newApps = "leash-new-apps"
    case overAllowance = "leash-over-allowance"
}
