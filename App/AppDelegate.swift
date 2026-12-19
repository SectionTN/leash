import AppKit
import LeashCore

/// Starts the app, and asks before Leash quits whether the filter should keep running.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let control: FilterControl
    let notifier: Notifier
    /// Set once the user has answered, so the quit that follows goes through.
    private var quitDecided = false
    /// A question or a turn-off is under way, so a second quit doesn't start another.
    private var deciding = false
    /// macOS takes one answer to each postponed quit.
    private var quitAnswered = false
    /// Answers a postponed quit when the turn-off takes too long.
    private var quitDeadline: Task<Void, Never>?
    private static let turnOffWait = Duration.seconds(3)
    /// The menu bar icon, absent when a script drives the app.
    private var statusItem: StatusItemController?

    override init() {
        let control = FilterControl()
        self.control = control
        notifier = Notifier(control: control)
        super.init()
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        guard !control.scripted else { return }
        #if DEBUG
            if Demo.isOn {
                if CommandLine.arguments.contains("-LeashDemoLight") {
                    NSApp.appearance = NSAppearance(named: .aqua)
                } else if CommandLine.arguments.contains("-LeashDemoDark") {
                    NSApp.appearance = NSAppearance(named: .darkAqua)
                }
                return
            }
        #endif
        notifier.start()
        control.afterRefresh = { [weak notifier] in notifier?.update() }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        Task { await notifier.refreshAuthorization() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if control.scripted {
            Task { await control.runArguments(CommandLine.arguments) }
        } else {
            WindowPresenter.followWindowCloses()
            statusItem = StatusItemController(control: control) { [weak self] in self?.requestQuit() }
            control.start()
            #if DIRECT
                startUpdates()
            #endif
        }
    }

    #if DIRECT
        /// The demo shows the updater's controls without starting it, so the preview never reaches the network.
        private func startUpdates() {
            #if DEBUG
                if Demo.isOn { return Updates.shared.showDemo() }
            #endif
            Updates.shared.start(control: control)
        }
    #endif

    /// Leash lives in the menu bar, so closing its last window leaves it running.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    /// Leash's own Quit asks inside the user's key press or click, the only time macOS lets Leash come forward.
    func requestQuit() {
        guard !deciding else { return }
        guard needsQuitDecision else { return NSApp.terminate(nil) }
        deciding = true
        guard QuitChoice.current == .ask else { return turnOffThenQuit() }
        let alert = Self.quitAlert()
        bringForward(alert)
        // The alert runs a turn later, outside the menu's handling of Command-Q, where Escape never reaches it.
        DispatchQueue.main.async { self.ask(alert) }
    }

    private var needsQuitDecision: Bool {
        #if DEBUG
            if Demo.isOn { return false }
        #endif
        #if DIRECT
            if Updates.shared.session.relaunching { return false }
        #endif
        return !(quitDecided || control.scripted || !control.filterEnabled || QuitChoice.current == .keepFiltering)
    }

    /// A quit that needs a decision is cancelled and decided outside it, since macOS won't activate a quitting app.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard needsQuitDecision else { return .terminateNow }
        if Self.quitFromOutside {
            // Logout, restart and other apps can't wait for a question, but a chosen turn-off still happens.
            guard QuitChoice.current == .turnFilterOff else { return .terminateNow }
            // A quit another app cancelled was answered already, so this one starts fresh.
            quitAnswered = false
            quitDeadline?.cancel()
            Task {
                await control.setEnabled(false)
                answerQuit()
            }
            // A logout can't wait on filter settings that won't save, so the quit goes ahead either way.
            quitDeadline = Task {
                try? await Task.sleep(for: Self.turnOffWait)
                guard !Task.isCancelled else { return }
                answerQuit()
            }
            return .terminateLater
        }
        if !deciding {
            deciding = true
            DispatchQueue.main.async { self.decideQuit() }
        }
        return .terminateCancel
    }

    private func answerQuit() {
        guard !quitAnswered else { return }
        quitAnswered = true
        quitDeadline?.cancel()
        quitDeadline = nil
        NSApp.reply(toApplicationShouldTerminate: true)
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
        let alert = Self.quitAlert()
        bringForward(alert)
        ask(alert)
    }

    private static func quitAlert() -> NSAlert {
        let alert = NSAlert()
        alert.messageText = "Keep limiting data after you quit Leash?"
        alert.informativeText =
            "Leash keeps counting and blocking without its app. You won't be able to change anything until you open Leash again."
        alert.addButton(withTitle: "Keep Limiting Data")
        alert.addButton(withTitle: "Turn Off and Quit")
        alert.addButton(withTitle: "Cancel").keyEquivalent = "\u{1b}"
        return alert
    }

    private func ask(_ alert: NSAlert) {
        switch alert.runModal() {
        case .alertFirstButtonReturn: quitNow()
        case .alertSecondButtonReturn: turnOffThenQuit()
        default: stayOpen(closing: alert.window)
        }
    }

    /// macOS activates Leash for a window that comes forward during the user's input, so the alert does before the popover closes.
    private func bringForward(_ alert: NSAlert) {
        WindowPresenter.comeForwardForAlert()
        alert.layout()
        // runModal doesn't move a window already on screen, so the alert is centered here.
        alert.window.center()
        alert.window.makeKeyAndOrderFront(nil)
        statusItem?.close()
    }

    private func quitNow() {
        quitDecided = true
        NSApp.terminate(nil)
    }

    /// Quits only once the filter is really off, so nobody is left with a filter and no app to change it.
    private func turnOffThenQuit() {
        statusItem?.close()
        Task {
            await control.setEnabled(false)
            guard control.filterEnabled else { return quitNow() }
            let alert = NSAlert()
            alert.messageText = "Leash couldn't turn itself off"
            alert.informativeText =
                "Leash is still counting and blocking, so it stays open. Try again, or turn it off in System Settings."
            bringForward(alert)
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
