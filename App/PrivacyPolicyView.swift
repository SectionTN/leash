import SwiftUI

struct PrivacyPolicyView: View {
    private static let policy: String = {
        guard let policy = bundledText("PrivacyPolicy") else {
            return "Leash couldn't open the privacy policy. Reinstall the app to restore the missing file."
        }
        #if DIRECT
            return [policy, bundledText("SparklePrivacy")].compactMap(\.self).joined(separator: "\n\n")
        #else
            return policy
        #endif
    }()

    var body: some View {
        TextSheet(title: "Leash privacy policy", text: Self.policy)
    }
}

/// A text file from the app's resources, without the blank lines around it.
func bundledText(_ name: String) -> String? {
    guard let url = Bundle.main.url(forResource: name, withExtension: "txt"),
        let text = try? String(contentsOf: url, encoding: .utf8)
    else { return nil }
    return text.trimmingCharacters(in: .whitespacesAndNewlines)
}

/// A titled text the user can scroll and select, closed with Done or Escape.
struct TextSheet: View {
    let title: String
    let text: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
            ScrollView {
                Text(verbatim: text).textSelection(.enabled)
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
