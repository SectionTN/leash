import SwiftUI

/// Count-only is on: every app is counted and none is blocked until Block Again.
struct CountOnlyBox: View {
    let control: FilterControl

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "eye").foregroundStyle(.secondary).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text("Just counting").bold()
                Text("Leash counts every app and blocks none until you turn blocking back on.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Block Again") { Task { await control.pause(nil) } }
            }
        }
        .modifier(Boxed())
    }
}
