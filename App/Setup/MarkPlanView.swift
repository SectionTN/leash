import LeashCore
import SwiftUI

/// The plan form for the network the Mac is on, in setup's step 3. The popover uses its parts and keeps the buttons in place.
struct MarkPlanView: View {
    let control: FilterControl
    let network: NetworkID
    @Binding var draft: PlanDraft
    let cancelTitle: String
    var marked: ((UUID) -> Void)? = nil
    let cancel: () -> Void
    @State private var marking = PlanMarking.editing

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            MarkPlanFields(control: control, network: network, draft: $draft, marking: marking)
            MarkPlanButtons(
                control: control, network: network, draft: draft, marking: $marking, cancelTitle: cancelTitle,
                marked: marked, cancel: cancel)
        }
    }
}
