import AppKit

/// Makes its window key each time the window comes on screen, without activating the app, and closes it on Esc.
final class KeyOnShowView: NSView {
    /// Runs on an Esc that no Cancel button in the window took.
    var onEscape: () -> Void = {}
    private var monitor: Any?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(self)
        monitor.map(NSEvent.removeMonitor)
        monitor = nil
        guard let window else { return }
        NotificationCenter.default.addObserver(
            self, selector: #selector(occlusionChanged), name: NSWindow.didChangeOcclusionStateNotification,
            object: window)
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.handle(event) ?? event
        }
        takeKey()
    }

    /// Esc reaches a Cancel button first, so a form in the popover cancels before the popover closes.
    private func handle(_ event: NSEvent) -> NSEvent? {
        guard let window, event.window === window, event.keyCode == 53 else { return event }
        // Esc first cancels what an input method is still composing, as in Japanese or Chinese typing.
        if let editor = window.firstResponder as? NSTextView, editor.hasMarkedText() { return event }
        if !window.performKeyEquivalent(with: event) { onEscape() }
        return nil
    }

    @objc private func occlusionChanged() {
        takeKey()
    }

    private func takeKey() {
        guard let window, window.occlusionState.contains(.visible), !window.isKeyWindow else { return }
        window.makeKey()
    }
}
