import Foundation
import Observation

/// Whether the dog shows and walks. Every open scene follows a change at once.
@MainActor @Observable
final class DogSettings {
    static let shared = DogSettings()

    private static let showsKey = "showsDog"
    private static let walksKey = "dogWalks"

    var shows: Bool { didSet { UserDefaults.standard.set(shows, forKey: Self.showsKey) } }
    /// Off keeps the dog where today's data ends, without moving there.
    var walks: Bool { didSet { UserDefaults.standard.set(walks, forKey: Self.walksKey) } }

    private init() {
        let defaults = UserDefaults.standard
        defaults.register(defaults: [Self.showsKey: true, Self.walksKey: true])
        shows = defaults.bool(forKey: Self.showsKey)
        walks = defaults.bool(forKey: Self.walksKey)
    }
}
