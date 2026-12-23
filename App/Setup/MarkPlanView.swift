import LeashCore
import SwiftUI

/// The plan form of setup's step 3, over the day its numbers give. The popover uses its parts and keeps the buttons in place.
struct MarkPlanView: View {
    let control: FilterControl
    let network: NetworkID
    @Binding var draft: PlanDraft
    let cancelTitle: String
    var marked: ((UUID) -> Void)? = nil
    let cancel: () -> Void
    @State private var marking = PlanMarking.editing

    /// The room the window needs with the card. A lower screen gets the sum in words, so the buttons stay on it.
    private static let cardRoom: CGFloat = 700

    private var showsCard: Bool {
        #if DEBUG
            if let room = Demo.room { return room >= Self.cardRoom }
        #endif
        return NSScreen.main.map { $0.visibleFrame.height >= Self.cardRoom } ?? false
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            MarkPlanFields(
                control: control, network: network, draft: $draft, indent: StepTitle.indent, explains: !showsCard)
            if showsCard { PlanDayCard(sum: draft.sum(now: control.now)) }
            MarkPlanButtons(
                control: control, network: network, draft: draft, marking: $marking, cancelTitle: cancelTitle,
                marked: marked, cancel: cancel)
        }
    }
}
