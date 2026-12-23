import LeashCore
import SwiftUI

/// What is left, as the largest thing on a scene. A long figure shrinks before it is cut.
struct LargeFigure: View {
    let bytes: Bytes
    let size: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Text(Wording.current.bytes(bytes, rounding: .down))
            .sceneTitle(size: size)
            .contentTransition(reduceMotion ? .identity : .numericText(value: Double(bytes)))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.75), value: bytes)
    }
}

extension Text {
    /// The heavy round type a scene uses for its figure, and for the title in its place.
    func sceneTitle(size: Double) -> some View {
        font(.system(size: size, weight: .black, design: .rounded)).tracking(size * -0.035)
            .lineLimit(1).minimumScaleFactor(0.6)
    }
}
