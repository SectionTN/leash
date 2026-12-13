import Observation

@MainActor @Observable
final class WindowRequests {
    enum Request: Equatable {
        case main(MainRoute)
        case popover
    }

    static let shared = WindowRequests()
    var pending: [Request] = []
}
