import LeashCore
import SwiftUI

/// Setup isn't finished: its three steps as the setup window sees them, and the way back into that window.
struct SetupNeededView: View {
    let control: FilterControl
    let actions: PopoverActions
    @AppStorage(SetupView.skippedPlanKey) private var savedSkip = false

    private var skippedPlan: Bool {
        #if DEBUG
            if Demo.isOn { return false }
        #endif
        return savedSkip
    }

    var body: some View {
        let checklist = control.setupChecklist(skippedPlan: skippedPlan)
        PopoverScroll(drawsEdge: true) {
            StatusCard(
                title: "Finish setting up Leash", message: "Nothing is counted or blocked yet.", control: control,
                actions: actions)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(checklist.steps) { step in
                    if step.number > 1 { Divider() }
                    SetupStepRow(step: step)
                }
            }
            .padding(.top, 16)
            .padding(.horizontal, PopoverView.inset)
        } footer: {
            HStack {
                Button("Open Leash", action: actions.openMain).keyboardShortcut("o").lightPill()
                Spacer()
                Button(action: actions.openSetup) {
                    PillTitle(
                        title: checklist.isUnderWay || control.setup.isStarted ? "Continue Setup" : "Set Up Leash",
                        height: 30)
                }
                .inkPill()
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 14)
            .padding([.horizontal, .bottom], PopoverView.inset)
        }
    }
}

/// One step with its number, or a tick once it is done.
private struct SetupStepRow: View {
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
