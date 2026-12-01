import Foundation

/// What Quit does with the filter, set in Settings. The filter keeps working when Leash isn't open.
enum QuitChoice: String, CaseIterable, Identifiable {
    case ask, keepFiltering, turnFilterOff

    static let key = "quitChoice"

    static var current: QuitChoice {
        UserDefaults.standard.string(forKey: key).flatMap(QuitChoice.init) ?? .ask
    }

    var id: Self { self }

    var title: String {
        switch self {
        case .ask: "Ask"
        case .keepFiltering: "Keep Filtering"
        case .turnFilterOff: "Turn the Filter Off"
        }
    }
}
