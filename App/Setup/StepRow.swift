import LeashCore
import SwiftUI

/// One row of the setup checklist, with the step's content under it while it is the current one.
struct StepRow<Content: View>: View {
    let step: SetupChecklist.Step
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            StepTitle(step: step)
            if step.state == .current { content() }
        }
        .accessibilityElement(children: .contain)
    }
}

/// What the current step says, in line with its title, and its buttons across the row.
struct StepBody<Words: View, Buttons: View>: View {
    @ViewBuilder let words: () -> Words
    @ViewBuilder let buttons: () -> Buttons

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 10) { words() }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, StepTitle.indent)
            HStack(spacing: 8) { buttons() }.lightPill().controlSize(.large)
        }
    }
}

/// One step with its number, or a tick once it is done.
struct StepTitle: View {
    /// From the left edge to the title, where the words of a step start too.
    static let indent: CGFloat = 32
    let step: SetupChecklist.Step
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 10) {
            marker.frame(width: 22, height: 22).accessibilityHidden(true)
            Text(step.title)
                .fontWeight(step.state == .current ? .semibold : .regular)
                .foregroundStyle(step.state == .later ? .secondary : .primary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityValue(step.state == .done ? "Done" : "Not done")
    }

    @ViewBuilder private var marker: some View {
        let isDark = scheme == .dark
        let number = Text("\(step.number)").font(.callout.bold()).monospacedDigit()
        switch step.state {
        case .done:
            Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(DayColour.ink)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(DayColour.field(.room), in: .circle)
        case .current:
            number.foregroundStyle(isDark ? DayColour.ink : .white)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(isDark ? .white : DayColour.ink, in: .circle)
        case .later:
            number.foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay { Circle().strokeBorder(.separator) }
        }
    }
}
