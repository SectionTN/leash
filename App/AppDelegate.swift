import AppKit
import LeashCore

/// Starts the app, and asks before Leash quits whether the filter should keep running.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let control = FilterControl()
    /// Set once the user has answered, so the quit that follows goes through.
    private var quitDecided = false
    /// A question or a turn-off is under way, so a second quit doesn't start another.
    private var deciding = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        if control.scripted {
            Task { await control.runArguments(CommandLine.arguments) }
        } else {
            WindowPresenter.followWindowCloses()
            control.start()
        }
    }

    /// Leash lives in the menu bar, so closing its last window leaves it running.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    /// A quit that needs a decision is cancelled and decided outside it, since macOS won't activate a quitting app.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if quitDecided || control.scripted || !control.filterEnabled || QuitChoice.current == .keepFiltering {
            return .terminateNow
        }
        if Self.quitFromOutside {
            // Logout, restart and other apps can't wait for a question, but a chosen turn-off still happens.
            guard QuitChoice.current == .turnFilterOff else { return .terminateNow }
            Task {
                await control.setEnabled(false)
                NSApp.reply(toApplicationShouldTerminate: true)
            }
            return .terminateLater
        }
        if !deciding {
            deciding = true
            DispatchQueue.main.async { self.decideQuit() }
        }
        return .terminateCancel
    }

    /// Logout, restart, shutdown and quits sent by other processes, which can't wait for a question.
    private static var quitFromOutside: Bool {
        guard let event = NSAppleEventManager.shared().currentAppleEvent,
            event.eventClass == kCoreEventClass, event.eventID == kAEQuitApplication
        else { return false }
        if event.attributeDescriptor(forKeyword: kAEQuitReason) != nil { return true }
        let sender = event.attributeDescriptor(forKeyword: keySenderPIDAttr)?.int32Value
        let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first
        return sender != dock?.processIdentifier
    }

    private func decideQuit() {
        guard QuitChoice.current == .ask else { return turnOffThenQuit() }
        let alert = NSAlert()
        alert.messageText = "Keep filtering after Leash quits?"
        alert.informativeText =
            "The filter keeps working without the app. You won't be able to change it until you open Leash again."
        alert.addButton(withTitle: "Keep Filtering")
        alert.addButton(withTitle: "Turn Off and Quit")
        alert.addButton(withTitle: "Cancel").keyEquivalent = "\u{1b}"
        WindowPresenter.comeForwardForAlert()
        switch alert.runModal() {
        case .alertFirstButtonReturn: quitNow()
        case .alertSecondButtonReturn: turnOffThenQuit()
        default: stayOpen(closing: alert.window)
        }
    }

    private func quitNow() {
        quitDecided = true
        NSApp.terminate(nil)
    }

    /// Quits only once the filter is really off, so nobody is left with a filter and no app to change it.
    private func turnOffThenQuit() {
        Task {
            await control.setEnabled(false)
            guard control.filterEnabled else { return quitNow() }
            let alert = NSAlert()
            alert.messageText = "Leash couldn't turn the filter off"
            alert.informativeText =
                "The filter is still on, so Leash stays open. Try again, or turn it off in System Settings."
            WindowPresenter.comeForwardForAlert()
            alert.runModal()
            stayOpen(closing: alert.window)
        }
    }

    /// The alert is still on screen when its answer comes back, so it doesn't count as a window left open.
    private func stayOpen(closing alertWindow: NSWindow) {
        deciding = false
        WindowPresenter.stayInMenuBar(closing: alertWindow)
    }
}
