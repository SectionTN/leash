import LeashCore
import SwiftUI

/// The popover on a plan, top to bottom: how much is left, what needs me, who used what, what can I do.
struct OnPlanView: View {
    let status: LeashStatus
    let control: FilterControl
    let actions: PopoverActions
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isPaused: Bool { if case .paused = status { true } else { false } }

    var body: some View {
        let digest = if case .onPlan(let digest) = status { digest } else { control.lastDigest }
        ScrollViewReader { reader in
            PopoverScroll(drawsEdge: isPaused || digest?.counting == .statistics) {
                DayCard(status: status, digest: digest, control: control, actions: actions)
                PopoverWarnings(control: control)
                if let digest {
                    PlanList(digest: digest, control: control, actions: actions, reader: reader, isFolded: isPaused)
                }
            } footer: {
                footer(digest)
            }
        }
        // The card, the list and the footer move as one.
        .animation(reduceMotion ? nil : PopoverView.resizing, value: DayCard.height(for: status))
    }

    /// A pause counts nothing, so only Open Leash stays.
    private func footer(_ digest: PlanDigest?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if !isPaused {
                if digest?.counting == .statistics {
                    statisticsBox.padding(.horizontal, PopoverView.boxInset).padding(.bottom, 14)
                }
                Divider().padding(.horizontal, PopoverView.inset)
            }
            // A used-up day has its Add Data button on the card.
            PopoverFooter(
                control: control, actions: actions,
                offersTopUp: !isPaused && digest.map { !$0.isOver || $0.countOnly } == true, offersPause: !isPaused
            )
            .padding(.top, isPaused ? 16 : 10)
            .padding([.horizontal, .bottom], PopoverView.inset)
        }
    }

    private var statisticsBox: some View {
        WarningBox(
            title: "Some usage may be missing", text: "Leash can miss short connections while packet counting is off."
        ) {
            Button("Try Again") { Task { await control.retryPacketCounting() } }
                .accessibilityLabel(SetupCheck.Action.retryCounting.accessibilityLabel)
        }
    }
}
