import LeashCore
import SwiftUI

/// The day a new plan gives, live while its fields are filled in. Fields that don't make a plan yet show the scene alone.
struct PlanDayCard: View {
    let sum: PlanSum?
    @Environment(\.controlActiveState) private var activity
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let height: CGFloat = 202
    private static let stage = DayStage.Style(
        scale: 0.55, band: 14, icon: 0, sunRise: 76, sunRadius: 20, hills: 42, meter: 30)

    /// The day starts, so the sun rises and the dog waits by the meter. Without data the dog is at the end of its leash.
    private var day: DayPicture {
        let mood = sum?.mood ?? .room
        return DayPicture(used: mood == .spent ? 1 : 0, clock: 0.018, mood: mood)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let sum { words(sum).transition(.opacity) }
        }
        .padding(.top, 10)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, minHeight: Self.height, alignment: .topLeading)
        .modifier(CardSurface(day: day, stage: Self.stage, playing: activity != .inactive))
        .animation(reduceMotion || !DogSettings.shared.walks ? nil : .easeOut(duration: 0.26), value: sum == nil)
    }

    private func words(_ sum: PlanSum) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .lastTextBaseline, spacing: 8) {
                Text("About").sceneWords()
                LargeFigure(left: sum.perDay, size: 42).foregroundStyle(DayColour.ink)
                Text("a day").sceneWords()
            }
            Text(sum.leftLine(.current)).font(.callout).monospacedDigit()
        }
        .modifier(SecondaryWords(mood: sum.mood))
        .spoken(sum.sentence(Wording.current.forVoiceOver))
    }
}
