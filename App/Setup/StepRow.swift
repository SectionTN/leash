import LeashCore
import SwiftUI

/// One row of the setup checklist: a tick and one line when done, the step's content when current, one grey line later.
struct StepRow<Content: View>: View {
    let step: SetupChecklist.Step
    @ViewBuilder let content: () -> Content

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            marker
            VStack(alignment: .leading, spacing: 10) {
                Text(step.title)
                    .font(step.state == .current ? .headline : .body)
                    .foregroundStyle(step.state == .later ? .secondary : .primary)
                if step.state == .current { content() }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private var marker: some View {
        switch step.state {
        case .done:
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).accessibilityLabel("Done")
        case .current:
            Image(systemName: "\(step.number).circle.fill").foregroundStyle(.tint).accessibilityHidden(true)
        case .later:
            Image(systemName: "\(step.number).circle").foregroundStyle(.secondary).accessibilityHidden(true)
        }
    }
}
