import LeashCore
import SwiftUI

/// The colour of a state, which fades to the next one while the scenes may move.
struct DayField: View {
    let mood: DayMood
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var still: Bool { reduceMotion || !DogSettings.shared.walks }

    var body: some View {
        // Only the colour takes this pace. The size of the field stays with the view around it.
        Rectangle().animation(still ? nil : .easeInOut(duration: 0.42)) {
            $0.foregroundStyle(DayColour.field(mood))
        }
    }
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
