import LeashCore
import SwiftUI

/// Puts a card's words over the day: the colour of its state, the scene and a thin edge.
struct CardSurface: ViewModifier {
    let day: DayPicture
    var stage = DayStage.Style()
    /// Shown over the scene, since a tag on the whole card also names its buttons.
    var help = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
    /// Light along the top edge.
    private static let shine = LinearGradient(
        stops: [.init(color: .white.opacity(0.45), location: 0), .init(color: .white.opacity(0), location: 0.05)],
        startPoint: .top, endPoint: .bottom)

    func body(content: Content) -> some View {
        content
            .foregroundStyle(DayColour.ink)
            .background { DayScene(day: day, stage: stage).help(help) }
            .background {
                // Only the colour takes this pace. The size of the field stays with the card.
                Rectangle().animation(reduceMotion ? nil : .easeInOut(duration: 0.42)) {
                    $0.foregroundStyle(DayColour.field(day.mood))
                }
            }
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
