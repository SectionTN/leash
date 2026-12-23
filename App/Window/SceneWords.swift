import LeashCore
import SwiftUI

/// The large figure of a window's scene with its lines beside it, standing on the figure's baseline.
struct SceneFigure: View {
    let figure: LargeFigure
    let lines: [String]
    /// Where a narrow window wraps the lines, before the figure shrinks.
    var linesWidth = Double.infinity

    var body: some View {
        HStack(alignment: .lastTextBaseline, spacing: 13) {
            figure.foregroundStyle(DayColour.ink)
                // The room over the digits would reach into the toolbar. Only the width shrinks the figure.
                .fixedSize(horizontal: false, vertical: true)
                .frame(height: figure.size * 0.96, alignment: .bottom)
            WidthLimit(width: linesWidth) {
                VStack(alignment: .leading, spacing: 1) {
                    ForEach(lines, id: \.self) { Text($0) }
                }
            }
            .sceneWords()
        }
    }
}

/// A title in the place of the large figure, with its sentence and the way out.
struct SceneNotice<Buttons: View>: View {
    let title: String
    let text: String
    let size: Double
    let measures: WindowMeasures
    /// More about the title, for its help tag and for VoiceOver.
    var help = ""
    var spokenHelp = ""
    @ViewBuilder let buttons: () -> Buttons

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            // Holds the top of the scene, which the title counts its baseline from.
            Color.clear.frame(width: 0, height: measures.hero)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).sceneTitle(size: size).foregroundStyle(DayColour.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityValue(spokenHelp)
                    .help(help)
                Text(text).sceneWords()
                HStack(spacing: 8) { buttons() }.controlSize(.large).padding(.top, 9)
            }
            .standing(on: measures.baseline(of: size))
        }
    }
}

/// Lets one view wrap at a width, and takes no more than the view needs. A frame would take all of it.
private struct WidthLimit: Layout {
    let width: Double

    private func proposal(_ proposal: ProposedViewSize) -> ProposedViewSize {
        ProposedViewSize(width: min(proposal.width ?? .infinity, width), height: proposal.height)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews.first?.sizeThatFits(self.proposal(proposal)) ?? .zero
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: self.proposal(proposal))
    }

    func explicitAlignment(
        of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews,
        cache: inout ()
    ) -> CGFloat? {
        subviews.first.map { bounds.minY + $0.dimensions(in: self.proposal(proposal))[guide] }
    }
}

extension View {
    /// Puts a line of the words `y` points under the top of the stack around them.
    func standing(on y: Double, by line: VerticalAlignment = .firstTextBaseline) -> some View {
        alignmentGuide(.top) { $0[line] - y }
    }

    /// The smaller words on a scene.
    func sceneWords() -> some View {
        font(.system(size: 14, weight: .semibold)).monospacedDigit().fixedSize(horizontal: false, vertical: true)
    }

    /// One element that reads a whole figure, with the numbers behind it in its help tag.
    func spoken(_ sentence: String, help: String = "") -> some View {
        // The shape keeps the ring of VoiceOver on the digits, whose line box is taller.
        accessibilityElement(children: .ignore).accessibilityLabel(sentence).help(help)
            .contentShape(.accessibility, .rect)
    }
}
