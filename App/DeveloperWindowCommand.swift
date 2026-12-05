#if DEBUG
    import SwiftUI

    /// The Window menu's way to the development window, in Debug builds only.
    struct DeveloperWindowCommand: View {
        @Environment(\.openWindow) private var openWindow

        var body: some View {
            Button("Developer Window") { WindowPresenter.show(.developer, using: openWindow) }
        }
    }
#endif
