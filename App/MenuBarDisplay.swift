import Foundation
import LeashCore
import Observation

/// Holds the menu bar style in memory so the status item and Settings follow a change at once.
@MainActor @Observable
private final class MenuBarDisplay {
    static let shared = MenuBarDisplay()
    static let key = "menuBarText"

    var text = UserDefaults.standard.string(forKey: MenuBarDisplay.key).flatMap(MenuBarText.init) ?? .iconOnly
}

extension MenuBarText {
    /// What the menu bar shows beside the icon, chosen in Settings and kept in UserDefaults.
    @MainActor static var current: MenuBarText {
        get { MenuBarDisplay.shared.text }
        set {
            MenuBarDisplay.shared.text = newValue
            UserDefaults.standard.set(newValue.rawValue, forKey: MenuBarDisplay.key)
        }
    }
}
