import SwiftUI

/// Problems with the saved settings and a waiting update, under the card of every state. The card's colour stays.
struct PopoverWarnings: View {
    let control: FilterControl

    var body: some View {
        Group {
            if let movedTo = control.setAsideURL { SettingsUnreadableBanner(movedTo: movedTo) }
            if control.saveProblem != nil { SaveFailedBanner() }
            #if DIRECT
                UpdateBanner()
                AutomaticChecksBanner(control: control)
            #endif
        }
        .padding(.top, 16)
        .padding(.horizontal, PopoverView.boxInset)
    }
}
