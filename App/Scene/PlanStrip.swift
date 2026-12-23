import LeashCore
import SwiftUI

/// The top of a sheet: its title on the scene, and what the fields under it come to while the user types.
struct PlanStrip: View {
    let title: String
    /// Nil shows the title alone.
    let sum: PlanSum?
    /// A plan Leash has lets the dog sit. A new one makes it look up.
    let pose: DayPicture.Pose
    @Environment(\.controlActiveState) private var activity
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The width of a sheet, with 20 points on both sides of the strip.
    static let sheetWidth: CGFloat = 480
    /// The dog alone at the right end of the strip, on its lower edge.
    private static let stage = DayStage.Style(
        scale: 0.43, band: 0, icon: 0, sunRise: 0, sunRadius: 0, hills: 0, meter: 311)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.title3.bold()).accessibilityAddTraits(.isHeader)
            // The line box of the figure ends under its baseline, and the words sit low on the strip.
            if let sum { figure(sum).padding(.bottom, -16).transition(.opacity) }
        }
        .padding(.leading, 16)
        .padding(.trailing, DogSettings.shared.shows ? 132 : 16)
        .frame(maxWidth: .infinity, minHeight: 96, alignment: .leading)
        .modifier(
            CardSurface(
                day: DayPicture(clock: 0, mood: sum?.mood ?? .room, pose: pose, face: nil), stage: Self.stage,
                playing: activity != .inactive)
        )
        .animation(reduceMotion || !DogSettings.shared.walks ? nil : .easeOut(duration: 0.26), value: sum == nil)
    }

    private func figure(_ sum: PlanSum) -> some View {
        HStack(alignment: .lastTextBaseline, spacing: 8) {
            LargeFigure(left: sum.perDay, size: 40)
            Text(sum.perDayLine(.current)).sceneWords().fixedSize().modifier(SecondaryWords(mood: sum.mood))
        }
        .spoken("\(Wording.current.spoken(sum.perDay, rounding: .down)) \(sum.perDayLine(.current))")
    }
}

/// The smaller words of a card, darker with Increase Contrast.
struct SecondaryWords: ViewModifier {
    let mood: DayMood
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        content.foregroundStyle(contrast == .increased ? DayColour.ink : DayColour.secondary(mood))
    }
}
