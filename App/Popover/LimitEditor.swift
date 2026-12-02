import LeashCore
import SwiftUI

/// The small popover behind Daily Limit…: one figure in MB, No Limit, and Set Limit.
struct LimitEditor: View {
    /// A petabyte a day, so a typed figure can't overflow the byte count.
    private static let largest = 1_000_000_000

    let appName: String
    let planName: String
    let set: (Bytes?) -> Void
    /// Text, so the figure is read on every keystroke instead of only on Return.
    @State private var text: String
    @Environment(\.dismiss) private var dismiss

    init(appName: String, planName: String, limit: Bytes?, set: @escaping (Bytes?) -> Void) {
        self.appName = appName
        self.planName = planName
        self.set = set
        _text = State(initialValue: limit.map { Int($0 / .megabyte).formatted(.number) } ?? "")
    }

    private var megabytes: Int? {
        (try? Int(text, format: .number)).flatMap { (1...Self.largest).contains($0) ? $0 : nil }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Daily limit for \(appName)").font(.headline)
            HStack {
                Text("Stop at")
                TextField("MB", text: $text)
                    .frame(width: 70)
                    .multilineTextAlignment(.trailing)
                    .accessibilityLabel("Megabytes a day")
                Text("MB a day")
            }
            Text("Only on \(planName). Always Allowed apps stop at their limit too.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("No Limit") { set(nil) }
                Spacer()
                Button("Set Limit") { megabytes.map { set(Bytes($0) * .megabyte) } }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(megabytes == nil)
            }
        }
        .padding()
        .frame(width: 280)
        // Inside the menu bar popover this one gets the keyboard only when it takes it.
        .background(PopoverKeyFocus { dismiss() })
        // Esc in the focused field closes just this editor, even while the outer popover holds the key window.
        .onExitCommand { dismiss() }
        // The outer popover edits this field, so its untitled window's first responder is reset or its Esc stops working.
        .onDisappear {
            if let window = NSApp.keyWindow, !window.styleMask.contains(.titled) { window.makeFirstResponder(nil) }
        }
    }
}
