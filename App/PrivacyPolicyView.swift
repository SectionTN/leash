import SwiftUI

struct PrivacyPolicyView: View {
    @Environment(\.dismiss) private var dismiss

    private static let policy: String = {
        guard let url = Bundle.main.url(forResource: "PrivacyPolicy", withExtension: "txt"),
            let text = try? String(contentsOf: url, encoding: .utf8)
        else {
            return "Leash couldn't open the privacy policy. Reinstall the app to restore the missing file."
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Leash privacy policy").font(.title2.bold()).accessibilityAddTraits(.isHeader)
            ScrollView {
                Text(verbatim: Self.policy).textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 440, height: 440)
        .onExitCommand { dismiss() }
    }
}
