import AppKit
import LeashCore
import SwiftUI

/// The part of a screen between the Dock and the menu bar, where a window's buttons have to stay.
@MainActor
enum ScreenRoom {
    static func area(of screen: NSScreen) -> ClosedRange<Double> {
        let usable = screen.visibleFrame
        #if DEBUG
            if let room = Demo.room { return (usable.maxY - room)...usable.maxY }
        #endif
        return usable.minY...usable.maxY
    }

    static func height(of screen: NSScreen) -> CGFloat {
        let area = area(of: screen)
        return area.upperBound - area.lowerBound
    }

    /// The height of a title bar, which differs between versions of macOS.
    static var titleBar: CGFloat { NSWindow.frameRect(forContentRect: .zero, styleMask: .titled).height }

    /// The height on the screen with the keyboard focus, for a window that isn't on a screen yet.
    static var height: CGFloat { NSScreen.main.map { height(of: $0) } ?? 700 }
}

extension EnvironmentValues {
    /// The height between the Dock and the menu bar on the window's own screen.
    @Entry var screenRoom: CGFloat?
}

extension View {
    /// Moves a window or a sheet up when it grows behind the Dock, and keeps the centre of a window that changes its width.
    /// The content learns how much room its screen has.
    func keepsWindowOnScreen() -> some View { modifier(KeptOnScreen()) }

    /// Never taller than the room on the window's screen, less `space`.
    func fitsScreen(less space: CGFloat) -> some View { modifier(FitsScreen(space: space)) }
}

private struct KeptOnScreen: ViewModifier {
    @State private var room: CGFloat?

    func body(content: Content) -> some View {
        content
            .environment(\.screenRoom, room)
            .background { WindowKeeper { room = $0 }.accessibilityHidden(true) }
    }
}

private struct FitsScreen: ViewModifier {
    let space: CGFloat
    @Environment(\.screenRoom) private var room

    func body(content: Content) -> some View { content.frame(maxHeight: (room ?? ScreenRoom.height) - space) }
}

private struct WindowKeeper: NSViewRepresentable {
    let found: (CGFloat) -> Void

    func makeNSView(context: Context) -> KeeperView { KeeperView(found: found) }

    func updateNSView(_ view: KeeperView, context: Context) { view.found = found }

    final class KeeperView: NSView {
        var found: (CGFloat) -> Void
        private var room: CGFloat?
        /// The width before the last change. macOS changes a window from its top left corner.
        private var width: Double?
        /// macOS places a window before it shows the first time. After that a closed one keeps its centre too.
        private var hasShown = false

        init(found: @escaping (CGFloat) -> Void) {
            self.found = found
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { nil }

        /// A closed window is on no screen, so the one under most of it counts.
        private var screen: NSScreen? {
            guard let window else { return nil }
            if let screen = (window.sheetParent ?? window).screen { return screen }
            let screens = NSScreen.screens
            return WindowPlace.screen(of: window.frame, among: screens.map(\.frame)).map { screens[$0] }
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            let center = NotificationCenter.default
            center.removeObserver(self)
            guard let window else { return }
            center.addObserver(
                self, selector: #selector(keepOnScreen), name: NSWindow.didResizeNotification, object: window)
            for name in [NSWindow.didChangeScreenNotification, NSWindow.didChangeOcclusionStateNotification] {
                center.addObserver(self, selector: #selector(measure), name: name, object: window)
            }
            // The Dock or the resolution changed.
            center.addObserver(
                self, selector: #selector(measure), name: NSApplication.didChangeScreenParametersNotification,
                object: nil)
            keepOnScreen()
            measure()
        }

        @objc private func measure() {
            guard let height = screen.map({ ScreenRoom.height(of: $0) }), height != room else { return }
            room = height
            // The view may be in the middle of an update.
            DispatchQueue.main.async { [weak self] in self?.found(height) }
        }

        @objc private func keepOnScreen() {
            guard let window else { return }
            let frame = window.frame
            let old = width ?? frame.width
            width = frame.width
            hasShown = hasShown || window.isVisible
            guard hasShown, let screen else { return }
            let area = ScreenRoom.area(of: screen)
            let up = WindowPlace.bottom(frame.minY, height: frame.height, on: area) - frame.minY
            // A sheet hangs from its window, so that window takes it along.
            let moved = window.sheetParent ?? window
            var origin = moved.frame.origin
            origin.y += max(0, min(up, area.upperBound - moved.frame.maxY))
            if moved === window {
                let sides = screen.visibleFrame
                origin.x = WindowPlace.left(frame.minX, width: frame.width, was: old, on: sides.minX...sides.maxX)
            }
            if origin != moved.frame.origin { moved.setFrameOrigin(origin) }
        }
    }
}
