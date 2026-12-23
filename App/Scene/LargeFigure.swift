import LeashCore
import SwiftUI

/// The largest thing on a scene. A long figure shrinks before it is cut.
struct LargeFigure: View {
    let text: String
    /// What the figure counts, which decides the way its digits roll.
    let bytes: Bytes
    let size: Double
    var rolls: Double = 0.75
    /// False while the window is in the background, so nothing moves there.
    var playing = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var still: Bool { reduceMotion || !playing || !DogSettings.shared.walks }

    var body: some View {
        Text(text)
            .sceneTitle(size: size)
            .contentTransition(still ? .identity : .numericText(value: Double(bytes)))
            .animation(still ? nil : .easeOut(duration: rolls), value: text)
    }
}

extension LargeFigure {
    /// What is left, rounded down.
    init(left bytes: Bytes, size: Double, playing: Bool = true) {
        self.init(text: Wording.current.bytes(bytes, rounding: .down), bytes: bytes, size: size, playing: playing)
    }
}

extension Text {
    /// The heavy round type a scene uses for its figure, and for the title in its place.
    func sceneTitle(size: Double) -> some View {
        font(.system(size: size, weight: .black, design: .rounded)).tracking(size * -0.035)
            .lineLimit(1).minimumScaleFactor(0.6)
    }
}
