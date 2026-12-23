import LeashCore
import SwiftUI

/// Puts a card's words over the day: the colour of its state, the scene and a thin edge.
struct CardSurface: ViewModifier {
    let day: DayPicture
    var stage = DayStage.Style()
    /// Shown over the scene, since a tag on the whole card also names its buttons.
    var help = ""
    /// False while the window around the card is in the background, so nothing moves there.
    var playing = true

    private static let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
    /// Light along the top edge.
    private static let shine = LinearGradient(
        stops: [.init(color: .white.opacity(0.45), location: 0), .init(color: .white.opacity(0), location: 0.05)],
        startPoint: .top, endPoint: .bottom)

    func body(content: Content) -> some View {
        content
            .foregroundStyle(DayColour.ink)
            .background { DayScene(day: day, stage: stage, playing: playing).help(help) }
            .background { DayField(mood: day.mood) }
            .clipShape(Self.shape)
            .overlay {
                ZStack {
                    Self.shape.strokeBorder(DayColour.ink.opacity(0.1), lineWidth: 0.5)
                    Self.shape.strokeBorder(Self.shine)
                }
                .allowsHitTesting(false)
            }
            // The card looks the same in dark mode, so its controls are the light ones.
            .environment(\.colorScheme, .light)
    }
}
