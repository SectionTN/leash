import SwiftUI

/// One row of the setup checklist: a tick and one line when done, the step's content when current, one grey line later.
struct StepRow<Content: View>: View {
    let number: Int
    let title: String
    let doneTitle: String
    let state: StepState
    @ViewBuilder let content: () -> Content

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            marker
            VStack(alignment: .leading, spacing: 10) {
                Text(state == .done ? doneTitle : title)
                    .font(state == .current ? .headline : .body)
                    .foregroundStyle(state == .later ? .secondary : .primary)
                if state == .current { content() }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private var marker: some View {
        switch state {
        case .done:
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).accessibilityLabel("Done")
        case .current:
            Image(systemName: "\(number).circle.fill").foregroundStyle(.tint).accessibilityHidden(true)
        case .later:
            Image(systemName: "\(number).circle").foregroundStyle(.secondary).accessibilityHidden(true)
        }
    }
}
