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

    /// The height of a title bar, which differs between versions of macOS.
    static var titleBar: CGFloat { NSWindow.frameRect(forContentRect: .zero, styleMask: .titled).height }

    /// The height on the screen with the keyboard focus.
    static var height: CGFloat {
        guard let screen = NSScreen.main else { return 700 }
        let area = area(of: screen)
        return area.upperBound - area.lowerBound
    }
}

extension View {
    /// Moves a window or a sheet up when it grows behind the Dock, and keeps the centre of a window that changes its width.
    func keepsWindowOnScreen() -> some View { background { WindowKeeper().accessibilityHidden(true) } }
}

private struct WindowKeeper: NSViewRepresentable {
    func makeNSView(context: Context) -> KeeperView { KeeperView() }

    func updateNSView(_ view: KeeperView, context: Context) {}

    final class KeeperView: NSView {
        /// The width before the last change. macOS changes a window from its top left corner.
        private var width: Double?
        /// macOS places a window before it shows the first time. After that a closed one keeps its centre too.
        private var hasShown = false

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            NotificationCenter.default.removeObserver(self)
            guard let window else { return }
            NotificationCenter.default.addObserver(
                self, selector: #selector(keepOnScreen), name: NSWindow.didResizeNotification, object: window)
            keepOnScreen()
        }

        @objc private func keepOnScreen() {
            guard let window else { return }
            let frame = window.frame
            let old = width ?? frame.width
            width = frame.width
            hasShown = hasShown || window.isVisible
            // A closed window is on no screen.
            guard hasShown, let screen = window.screen ?? NSScreen.screens.first(where: { $0.frame.intersects(frame) })
            else { return }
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
