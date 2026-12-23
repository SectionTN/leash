import Observation

@MainActor @Observable
final class WindowRequests {
    enum SettingsTab: Hashable { case general, appearance, notifications, setup }
    var settingsTab: SettingsTab = .general

    enum Request: Equatable {
        case main(MainRoute)
        case popover
        case notificationSettings
    }

    static let shared = WindowRequests()
    var pending: [Request] = []
}
