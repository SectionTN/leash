import Foundation

/// What the menu bar shows beside the icon, chosen in Settings.
public enum MenuBarText: String, CaseIterable, Sendable {
    case iconOnly, dataLeft, percentUsed

    public var title: String {
        switch self {
        case .iconOnly: "Icon Only"
        case .dataLeft: "Icon and Data Left"
        case .percentUsed: "Icon and Percent Used"
        }
    }
}

extension LeashStatus {
    /// "400 MB" left, rounded down, or "60%" of today's data used. Nil off a plan, so the icon stands alone.
    public func menuBarText(_ style: MenuBarText, wording: Wording) -> String? {
        guard case .onPlan(let digest) = self else { return nil }
        switch style {
        case .iconOnly:
            return nil
        case .dataLeft:
            return wording.bytes(digest.left, rounding: .down)
        case .percentUsed:
            // Rounded down, so 100% means nothing is left.
            let percent = digest.isOver ? 100 : Int(Double(digest.used) * 100 / Double(digest.limit))
            return percent.formatted(.percent.locale(wording.locale))
        }
    }
}
