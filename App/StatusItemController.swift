import AppKit
import LeashCore
import SwiftUI

/// The menu bar icon and its popover. The button has an action, because VoiceOver can't open a MenuBarExtra on macOS 27.
@MainActor
final class StatusItemController: NSObject, NSPopoverDelegate {
    private let control: FilterControl
    private let quit: () -> Void
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
    private var shownGlyph: MenuBarGlyph?
    private var shownLabel: String?
    /// The app the user was in when the popover opened.
    private var frontApp: NSRunningApplication?

    init(control: FilterControl, quit: @escaping () -> Void) {
        self.control = control
        self.quit = quit
        super.init()
        // A fixed name keeps the icon's place in the menu bar across launches.
        item.autosaveName = "me.sectiontn.leash"
        popover.behavior = .transient
        popover.delegate = self
        guard let button = item.button else { return }
        button.target = self
        button.action = #selector(toggle)
        let offer = NSHostingView(rootView: SetupOffer(control: control))
        offer.frame = NSRect(x: 0, y: 0, width: 1, height: 1)
        offer.setAccessibilityElement(false)
        button.addSubview(offer)
        follow()
    }

    @objc private func toggle() {
        if popover.isShown { close() } else { show() }
    }

    /// An open popover holds back Leash's activation, so it closes once a window or alert has come forward.
    func close() {
        popover.close()
    }

    private func show() {
        guard let button = item.button else { return }
        let view = PopoverView(control: control, close: { [weak self] in self?.close() }, quit: quit)
        let host = NSHostingController(rootView: view)
        // Without a preferred size the popover opens far below the icon.
        host.sizingOptions = [.preferredContentSize]
        popover.contentViewController = host
        frontApp = NSWorkspace.shared.frontmostApplication
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        // Key without activating Leash, so its shortcuts and Esc work while the front app stays in front.
        host.view.window?.makeKey()
    }

    /// A fresh view for every open, so appear, disappear and tasks follow each open and close.
    func popoverDidClose(_ notification: Notification) {
        // A close that lands after a quick reopen leaves the new view alone.
        guard !popover.isShown else { return }
        popover.contentViewController = nil
        WindowPresenter.handBack(to: frontApp)
    }

    /// Redraws the glyph and the VoiceOver label when the status they show changes.
    private func follow() {
        let status = withObservationTracking {
            control.status
        } onChange: { [weak self] in
            DispatchQueue.main.async { self?.follow() }
        }
        let glyph = status.glyph
        let label = status.accessibilityLabel(locale: .autoupdatingCurrent)
        guard glyph != shownGlyph || label != shownLabel, let button = item.button else { return }
        if glyph != shownGlyph { button.image = NSImage(named: glyph.rawValue) }
        button.setAccessibilityLabel(label)
        shownGlyph = glyph
        shownLabel = label
    }
}
