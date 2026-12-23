import SwiftUI

/// What went wrong with the saved settings, under the card of every state. It never changes the card's colour.
struct PopoverWarnings: View {
    let control: FilterControl

    var body: some View {
        Group {
            if let movedTo = control.setAsideURL { SettingsUnreadableBanner(movedTo: movedTo) }
            if control.saveProblem != nil { SaveFailedBanner() }
        }
        .padding(.top, 16)
        .padding(.horizontal, PopoverView.boxInset)
    }
}
