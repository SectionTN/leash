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

    /// The height on the screen with the keyboard focus.
    static var height: CGFloat {
        guard let screen = NSScreen.main else { return 700 }
        let area = area(of: screen)
        return area.upperBound - area.lowerBound
    }
}

extension View {
    /// Moves a window or a sheet up when it grows behind the Dock, since its top edge stays in place while it grows.
    func keepsWindowOnScreen() -> some View { background { WindowKeeper().accessibilityHidden(true) } }
}

private struct WindowKeeper: NSViewRepresentable {
    func makeNSView(context: Context) -> KeeperView { KeeperView() }

    func updateNSView(_ view: KeeperView, context: Context) {}

    final class KeeperView: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            NotificationCenter.default.removeObserver(self)
            guard let window else { return }
            NotificationCenter.default.addObserver(
                self, selector: #selector(keepOnScreen), name: NSWindow.didResizeNotification, object: window)
            keepOnScreen()
        }

        @objc private func keepOnScreen() {
            guard let window, window.isVisible, let screen = window.screen else { return }
            let area = ScreenRoom.area(of: screen)
            let up = WindowPlace.bottom(window.frame.minY, height: window.frame.height, on: area) - window.frame.minY
            // A sheet hangs from its window, so that window takes it along.
            let moved = window.sheetParent ?? window
            let shift = min(up, area.upperBound - moved.frame.maxY)
            guard shift > 0 else { return }
            moved.setFrameOrigin(NSPoint(x: moved.frame.minX, y: moved.frame.minY + shift))
        }
    }
}
