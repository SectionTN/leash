import AppKit
import LeashCore
import SwiftUI

/// The Daily limit cell: "None" or a size, and a field in megabytes while the limit is being typed.
struct LimitCell: View {
    let limit: Bytes?
    @Binding var editing: Bool
    /// Called with a changed limit only. Nil removes the limit.
    let commit: (Bytes?) -> Void
    @State private var text = ""
    @FocusState private var focused: Bool

    private var wording: Wording { .current }

    var body: some View {
        if editing {
            HStack(spacing: 4) {
                TextField("Daily limit", text: $text, prompt: Text("None"))
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 64)
                    .focused($focused)
                    .onSubmit { submit() }
                    .onExitCommand { end() }
                    .accessibilityLabel("Daily limit in megabytes")
                Text("MB").foregroundStyle(.secondary)
            }
            .onAppear { text = LimitText.text(limit, locale: .autoupdatingCurrent) }
            .task { focused = true }
            .onChange(of: focused) { _, isFocused in
                if !isFocused { leave() }
            }
            // A row scrolled or filtered away takes its field with it, so the edit ends with what was saved.
            .onDisappear {
                if editing { editing = false }
            }
        } else {
            Text(limit.map { wording.bytes($0) } ?? "None")
                .monospacedDigit()
                .foregroundStyle(limit == nil ? .secondary : .primary)
                .accessibilityLabel("Daily limit")
                .accessibilityValue(limit.map { wording.forVoiceOver.bytes($0) } ?? "None")
        }
    }

    /// Return keeps the field open on text that isn't a limit, as a formatted field does.
    private func submit() {
        guard editing else { return }
        guard let entry = LimitText.parse(text, locale: .autoupdatingCurrent) else { return NSSound.beep() }
        save(entry)
        end()
    }

    /// A click elsewhere saves a limit and drops text that isn't one.
    private func leave() {
        guard editing else { return }
        if let entry = LimitText.parse(text, locale: .autoupdatingCurrent) { save(entry) }
        editing = false
    }

    /// Return and Esc give the keyboard back to the table, as AppKit does when a cell's edit ends.
    private func end() {
        let window = NSApp.keyWindow
        var view = window?.firstResponder as? NSView
        while let current = view, !(current is NSTableView) { view = current.superview }
        editing = false
        // A turn later, once the field has finished ending its own edit.
        if let table = view { DispatchQueue.main.async { window?.makeFirstResponder(table) } }
    }

    private func save(_ entry: LimitEntry) {
        let typed: Bytes? =
            switch entry {
            case .noLimit: nil
            case .limit(let bytes): bytes
            }
        if typed != limit { commit(typed) }
    }
}
