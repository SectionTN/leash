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
    /// A long list scrolls instead of filling a tall display.
    private static let tallest: CGFloat = 900
    /// The height the open popover may take.
    private var room: CGFloat = 700
    private var shownGlyph: MenuBarGlyph?
    private var shownLabel: String?
    private var shownTitle: String?
    /// The app the user was in when the popover opened.
    private var frontApp: NSRunningApplication?
    private var appearance: NSKeyValueObservation?

    init(control: FilterControl, quit: @escaping () -> Void) {
        self.control = control
        self.quit = quit
        super.init()
        // A fixed name keeps the icon's place in the menu bar across launches.
        item.autosaveName = "me.sectiontn.leash"
        popover.behavior = .transient
        popover.delegate = self
        // Without its own appearance the popover takes the menu bar's, which follows the desktop picture.
        appearance = NSApp.observe(\.effectiveAppearance, options: .initial) { [popover] app, _ in
            MainActor.assumeIsolated { popover.appearance = app.effectiveAppearance }
        }
        guard let button = item.button else { return }
        button.target = self
        button.action = #selector(toggle)
        // Even digits, so the icon doesn't shift as the figure beside it changes.
        button.font = .monospacedDigitSystemFont(ofSize: NSFont.menuBarFont(ofSize: 0).pointSize, weight: .regular)
        let offer = NSHostingView(
            rootView: WindowOpener(control: control) { [weak self] in self?.showPopover() })
        offer.frame = NSRect(x: 0, y: 0, width: 1, height: 1)
        offer.setAccessibilityElement(false)
        button.addSubview(offer)
        follow()
    }

    @objc private func toggle() {
        if popover.isShown { close() } else { showPopover() }
    }

    /// An open popover holds back Leash's activation, so it closes once a window or alert has come forward.
    func close() {
        popover.close()
    }

    func showPopover() {
        guard !popover.isShown, let button = item.button else { return }
        room = min(Self.room(under: button), Self.tallest)
        let view = PopoverView(
            control: control, maxHeight: room, resize: { [weak self] in self?.resize(to: $0) },
            close: { [weak self] in self?.close() }, quit: quit)
        let host = NSHostingController(rootView: view)
        host.sizingOptions = []
        popover.contentViewController = host
        // Without a size of its own the popover opens far below the icon.
        popover.contentSize = fitted(host.sizeThatFits(in: CGSize(width: CGFloat.infinity, height: .infinity)))
        frontApp = NSWorkspace.shared.frontmostApplication
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        // Key without activating Leash, so its shortcuts and Esc work while the front app stays in front.
        host.view.window?.makeKey()
    }

    /// The content moves on its own, so the popover must not animate its size too.
    private func resize(to size: CGSize) {
        popover.animates = false
        popover.contentSize = fitted(size)
        popover.animates = true
    }

    /// In whole points, and never past the room under the icon.
    private func fitted(_ size: CGSize) -> CGSize {
        CGSize(width: size.width, height: min(size.height.rounded(.up), room))
    }

    /// From the icon to the bottom of the usable screen, less the arrow and the edges AppKit adds around the content.
    private static func room(under button: NSView) -> CGFloat {
        #if DEBUG
            if let room = Demo.room { return room }
        #endif
        // The icon hangs lower for a moment after launch, so the menu bar is no measure.
        guard let icon = button.window, let screen = icon.screen else { return 700 }
        return (icon.frame.minY - screen.visibleFrame.minY - 30).rounded(.down)
    }

    /// A fresh view for every open, so appear, disappear and tasks follow each open and close.
    func popoverDidClose(_ notification: Notification) {
        // A close that lands after a quick reopen leaves the new view alone.
        guard !popover.isShown else { return }
        popover.contentViewController = nil
        WindowPresenter.handBack(to: frontApp)
    }

    /// Redraws the glyph, the text beside it and the VoiceOver label when the status or the chosen text changes.
    private func follow() {
        let (status, style) = withObservationTracking {
            (control.status, MenuBarText.current)
        } onChange: { [weak self] in
            DispatchQueue.main.async { self?.follow() }
        }
        let glyph = status.glyph
        let label = status.accessibilityLabel(locale: .autoupdatingCurrent)
        let title = status.menuBarText(style, wording: .current) ?? ""
        guard glyph != shownGlyph || label != shownLabel || title != shownTitle, let button = item.button else {
            return
        }
        if glyph != shownGlyph { button.image = NSImage(named: glyph.rawValue) }
        if title != shownTitle {
            button.title = title
            button.imagePosition = title.isEmpty ? .imageOnly : .imageLeading
        }
        button.setAccessibilityLabel(label)
        shownGlyph = glyph
        shownLabel = label
        shownTitle = title
    }
}
