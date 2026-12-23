import LeashCore
import SwiftUI

/// The colours of a day. They are the same in light and dark mode.
enum DayColour {
    static let ink = Color(red: 17 / 255, green: 14 / 255, blue: 23 / 255)
    /// The dog's legs on the far side.
    static let far = Color(red: 43 / 255, green: 38 / 255, blue: 57 / 255)

    /// The colour behind the scene, which says how the day stands.
    static func field(_ mood: DayMood) -> Color {
        switch mood {
        case .room: Color(red: 53 / 255, green: 199 / 255, blue: 107 / 255)
        case .low, .attention: Color(red: 255 / 255, green: 178 / 255, blue: 26 / 255)
        case .spent: Color(red: 255 / 255, green: 90 / 255, blue: 60 / 255)
        case .paused, .off: Color(red: 183 / 255, green: 174 / 255, blue: 242 / 255)
        case .noPlan: Color(red: 169 / 255, green: 221 / 255, blue: 243 / 255)
        case .offline: Color(red: 213 / 255, green: 210 / 255, blue: 221 / 255)
        }
    }

    /// The smaller words on a field. Red is darker than the others, so they are darker there too.
    static func secondary(_ mood: DayMood) -> Color { ink.opacity(mood == .spent ? 0.9 : 0.8) }

    /// The same light lies over every field, so only the field changes with the day.
    static let light = LinearGradient(
        stops: [
            .init(color: .white.opacity(0.26), location: 0), .init(color: .white.opacity(0.06), location: 0.44),
            .init(color: ink.opacity(0), location: 0.6), .init(color: ink.opacity(0.08), location: 1),
        ], startPoint: .top, endPoint: .bottom)

    /// How dark the path is under the app that used most, the next one and so on.
    private static let strengths = [1, 0.78, 0.6, 0.45, 0.38]
    /// The parts too narrow for an icon.
    static let rest = path(0.3)
    /// What is left of the day.
    static let ground = ink.opacity(0.14)

    static func part(_ index: Int) -> Color { path(strengths[min(index, strengths.count - 1)]) }

    /// The light and the ground already take 20% of the field there, so the ink over them adds the rest.
    private static func path(_ strength: Double) -> Color { ink.opacity(1 - (1 - strength) / 0.8) }

    static let ear = Gradient(stops: [
        .init(color: Color(red: 91 / 255, green: 83 / 255, blue: 121 / 255), location: 0),
        .init(color: Color(red: 47 / 255, green: 42 / 255, blue: 65 / 255), location: 0.45),
        .init(color: Color(red: 21 / 255, green: 17 / 255, blue: 29 / 255), location: 1),
    ])
}
