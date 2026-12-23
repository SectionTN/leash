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
                    StepTitle(step: step)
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
