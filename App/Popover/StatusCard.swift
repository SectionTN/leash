import LeashCore
import SwiftUI

/// The short scene over a state without a plan, with More in its corner.
struct SceneStrip: View {
    let control: FilterControl
    let actions: PopoverActions

    var body: some View {
        let day = control.status.picture(at: DayClock.fraction(of: control.now, calendar: .leash))
        MoreMenu(actions: actions)
            .padding(14)
            // A dog that lies down needs less height.
            .frame(maxWidth: .infinity, minHeight: day.pose == .nap ? 124 : 150, alignment: .topTrailing)
            .modifier(CardSurface(day: day, stage: .strip))
            .accessibilityElement(children: .contain)
    }
}

/// The top of the popover without a plan to count on: the scene, what is true now and what to do about it.
struct StatusCard<Buttons: View>: View {
    let title: String
    var message = ""
    var busy = false
    let control: FilterControl
    let actions: PopoverActions
    @ViewBuilder let buttons: () -> Buttons

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SceneStrip(control: control, actions: actions)
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Text(title)
                            .font(.system(size: 24, weight: .black, design: .rounded))
                            .tracking(-0.7)
                            .accessibilityAddTraits(.isHeader)
                            // Before More, which lies on the scene above it.
                            .accessibilitySortPriority(1)
                        if busy { ProgressView().controlSize(.small) }
                    }
                    if !message.isEmpty { Text(message).foregroundStyle(.secondary) }
                }
                .fixedSize(horizontal: false, vertical: true)
                if Buttons.self != EmptyView.self {
                    HStack(spacing: 8) { buttons() }.controlSize(.large)
                }
            }
            .padding(.top, 13)
            .padding(.horizontal, PopoverView.inset)
            PopoverWarnings(control: control)
        }
    }
}

extension StatusCard where Buttons == EmptyView {
    init(title: String, message: String = "", busy: Bool = false, control: FilterControl, actions: PopoverActions) {
        self.init(title: title, message: message, busy: busy, control: control, actions: actions) { EmptyView() }
    }
}
