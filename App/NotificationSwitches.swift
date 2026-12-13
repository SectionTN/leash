import Foundation
import LeashCore
import Observation

@MainActor @Observable
final class NotificationSwitches {
    private static let key = "notificationSwitches"
    private var preferences: NotificationPreferences {
        didSet { defaults?.set(preferences.saved, forKey: Self.key) }
    }
    private let defaults: UserDefaults?

    init(defaults: UserDefaults?) {
        self.defaults = defaults
        preferences = NotificationPreferences(saved: defaults?.dictionary(forKey: Self.key) as? [String: Bool] ?? [:])
    }

    var enabled: Set<MomentKind> { preferences.enabled }

    var notify: Bool {
        get { preferences.notify }
        set { preferences.notify = newValue }
    }

    func isOn(_ kind: MomentKind) -> Bool {
        enabled.contains(kind)
    }

    func set(_ kind: MomentKind, on: Bool) {
        preferences.set(kind, on: on)
    }
}
