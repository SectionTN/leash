import LeashCore
import SwiftUI

/// What Daily Limit… asks: one figure in MB, No Limit, and Set Limit. A popover in the menu bar, a sheet in the window.
struct LimitEditor: View {
    let appName: String
    /// Nil when the limit is for several apps.
    let icon: NSImage?
    let planName: String
    /// A sheet needs its own way out. A popover closes on a click outside it.
    let showsCancel: Bool
    let set: (Bytes?) -> Void
    /// Text, so the figure is read on every keystroke instead of only on Return.
    @State private var text: String
    @Environment(\.dismiss) private var dismiss

    init(
        appName: String, icon: NSImage?, planName: String, limit: Bytes?, showsCancel: Bool = false,
        set: @escaping (Bytes?) -> Void
    ) {
        self.appName = appName
        self.icon = icon
        self.planName = planName
        self.showsCancel = showsCancel
        self.set = set
        _text = State(initialValue: LimitText.text(limit, locale: .autoupdatingCurrent))
    }

    /// Nil while the text isn't a limit. No Limit has its own button, so empty text sets nothing.
    private var limit: Bytes? {
        if case .limit(let bytes) = LimitText.parse(text, locale: .autoupdatingCurrent) { bytes } else { nil }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 9) {
                if let icon { Image(nsImage: icon).resizable().frame(width: 26, height: 26).accessibilityHidden(true) }
                Text("Daily limit for \(appName)").font(.system(size: 14, weight: .bold))
                    .fixedSize(horizontal: false, vertical: true)
            }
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
                Button("No Limit") { set(nil) }.lightPill()
                Spacer()
                if showsCancel { Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction).lightPill() }
                Button("Set Limit") { limit.map { set($0) } }
                    .inkPill()
                    .keyboardShortcut(.defaultAction)
                    .disabled(limit == nil)
            }
        }
        .padding()
        .frame(width: 292)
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
