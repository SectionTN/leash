import LeashCore
import SwiftUI

/// The colour of a state, which fades to the next one while the scenes may move.
struct DayField: View {
    let mood: DayMood
    @Environment(\.self) private var environment
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// A still colour changes in no time. Without an animation of its own it would take the one of the view around it.
    private var pace: Animation {
        reduceMotion || !DogSettings.shared.walks ? .linear(duration: 0) : .easeInOut(duration: 0.42)
    }

    var body: some View {
        // Only the colour takes this pace. The size of the field stays with the view around it.
        Rectangle().animation(pace) {
            $0.modifier(FieldColour(colour: DayColour.field(mood).resolve(in: environment)))
        }
    }
}

/// Goes through the colours between two states. A foreground style by itself changes in one step.
private struct FieldColour: ViewModifier, @MainActor Animatable {
    var colour: Color.Resolved

    var animatableData: Color.Resolved.AnimatableData {
        get { colour.animatableData }
        set { colour.animatableData = newValue }
    }

    func body(content: Content) -> some View { content.foregroundStyle(Color(colour)) }
}

/// The scene without its day: the field, the light, the hills and the ground.
struct DayLand: View {
    let mood: DayMood
    let style: DayStage.Style

    var body: some View {
        Canvas { context, size in
            DayPainter.paintLand(context, on: DayStage(size: size, style: style))
        }
        .background { DayColour.light }
        .background { DayField(mood: mood) }
        .accessibilityHidden(true)
    }
}
