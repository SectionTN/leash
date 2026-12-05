import SwiftUI

/// Adds a data plan for the network the Mac is on, or adds that network to a plan.
struct AddPlanSheet: View {
    let control: FilterControl
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Add Data Plan").font(.headline)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
        .frame(width: 350)
    }
}
