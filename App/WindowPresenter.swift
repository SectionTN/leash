import AppKit
import SwiftUI

/// Brings the app's windows in front with keyboard focus, and takes the Dock icon away when the last one closes.
@MainActor
enum WindowPresenter {
    static func show(_ id: WindowID, using openWindow: OpenWindowAction) {
        comeForward(withDockIcon: true)
        openWindow(id: id.rawValue)
    }

    /// Opens the main window on a plan, on a filter over its apps, or on the plan's edit sheet.
    static func show(_ id: WindowID, route: MainRoute, using openWindow: OpenWindowAction) {
        MainRouter.shared.pending = route
        show(id, using: openWindow)
    }

    static func showSettings(using openSettings: OpenSettingsAction) {
        comeForward(withDockIcon: true)
        openSettings()
    }

    /// An alert from the menu bar needs the keyboard, and only a regular app reliably gets it.
    static func comeForwardForAlert() {
        comeForward(withDockIcon: true)
    }

    /// After a cancelled quit, an app with no window open goes back to the menu bar alone.
    static func stayInMenuBar(closing alertWindow: NSWindow) {
        if !hasOpenWindow(besides: alertWindow) { NSApp.setActivationPolicy(.accessory) }
    }

    /// After an alert that another component ran and put away, an app with no window open goes back to the menu bar alone.
    static func stayInMenuBarWithoutWindows() {
        if !hasOpenWindow(besides: nil) { NSApp.setActivationPolicy(.accessory) }
    }

    /// A menu opened in the popover activates Leash, so with no window open the keyboard goes back to the app the user was in.
    static func handBack(to app: NSRunningApplication?) {
        guard NSApp.isActive, !hasOpenWindow(besides: nil), let app, app != .current else { return }
        NSApp.yieldActivation(to: app)
        app.activate()
    }

    /// A minimized window still counts, so it isn't stranded without a Dock icon.
    private static func hasOpenWindow(besides closing: NSWindow?) -> Bool {
        NSApp.windows.contains {
            $0 !== closing && $0.styleMask.contains(.titled) && ($0.isVisible || $0.isMiniaturized)
        }
    }

    /// Called once at launch. Going back to an accessory app hands focus back to the app the user was in.
    static func followWindowCloses() {
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: nil, queue: .main) {
            notification in
            let closing = notification.object as? NSWindow
            MainActor.assumeIsolated {
                // The popover's panel isn't titled, so its closing never takes the Dock icon away.
                guard let closing, closing.styleMask.contains(.titled) else { return }
                if !hasOpenWindow(besides: closing) { NSApp.setActivationPolicy(.accessory) }
            }
        }
    }

    private static func comeForward(withDockIcon: Bool) {
        if withDockIcon { NSApp.setActivationPolicy(.regular) }
        // On macOS 27.2 this deprecated call is the only one that brings a window in front from the menu bar.
        NSApp.activate(ignoringOtherApps: true)
    }
}
