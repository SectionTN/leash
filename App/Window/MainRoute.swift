import Foundation
import LeashCore
import Observation

/// What the main window opens on: a plan, a filter over its apps, and the plan's edit sheet.
struct MainRoute: Hashable, Codable {
    /// Nil follows the plan the Mac is on.
    var plan: UUID?
    var filter: AppFilter = .all
    var editing = false
    var adding: NetworkID?
}

/// Hands a route to the main window, since a Window scene takes no value. The window takes the route and clears it.
@MainActor @Observable
final class MainRouter {
    static let shared = MainRouter()

    var pending: MainRoute?
}
