import SwiftUI

/// Edits a data plan and the networks it covers.
struct EditPlanSheet: View {
    let control: FilterControl
    let plan: UUID
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Edit Data Plan").font(.headline)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
        .frame(width: 400)
    }
}
