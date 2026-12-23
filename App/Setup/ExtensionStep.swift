import AppKit
import LeashCore
import SwiftUI

/// Step 1: installs the extension, then follows macOS through approval, a restart, the wrong folder or a failure.
struct ExtensionStep: View {
    let setup: ExtensionSetup
    let later: () -> Void
    @Environment(\.appearsActive) private var appearsActive
    @State private var cameBack = false
    @State private var checking = false

    var body: some View {
        switch setup.phase {
        case .unknown, .notInstalled, .installing, .active: before
        case .checkFailed: checkFailed
        case .waitingForApproval(let since): waiting(since: since)
        case .needsRestart: restart
        case .wrongFolder: wrongFolder
        case .failed(let details): failed(details)
        }
    }

    private var before: some View {
        StepBody {
            Text("Leash needs a part that runs inside macOS. macOS asks you to turn it on in System Settings.")
        } buttons: {
            laterButton("Set Up Later")
            Spacer()
            if busy { ProgressView().controlSize(.small) }
            Button("Install") { Task { await setup.install() } }
                .keyboardShortcut(.defaultAction)
                .inkPill()
                .disabled(busy)
        }
    }

    /// The first check is still out, or an install is under way.
    private var busy: Bool { setup.phase == .unknown || setup.phase == .installing }

    private var checkFailed: some View {
        StepBody {
            Text("Leash couldn't check whether its extension is on. If this keeps happening, choose Install.")
        } buttons: {
            laterButton("Set Up Later")
            Spacer()
            if checking { ProgressView().controlSize(.small) }
            Button("Install") { Task { await setup.install() } }
                .disabled(checking || setup.isChanging)
            Button(SetupCheck.Action.retryExtensionCheck.title) {
                checking = true
                Task {
                    await setup.check()
                    checking = false
                }
            }
            .accessibilityLabel(SetupCheck.Action.retryExtensionCheck.accessibilityLabel)
            .keyboardShortcut(.defaultAction)
            .inkPill()
            .disabled(checking || setup.isChanging)
        }
    }

    /// Still waiting shows after a minute, or once the user comes back to this window without approving.
    private func waiting(since: Date) -> some View {
        TimelineView(.periodic(from: .now, by: 5)) { context in
            if cameBack || context.date.timeIntervalSince(since) >= 60 { stillWaiting } else { firstWait }
        }
        .onChange(of: appearsActive) { wasActive, isActive in
            guard isActive, !wasActive else { return }
            cameBack = true
            Task { await setup.check() }
        }
    }

    private var firstWait: some View {
        StepBody {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Waiting for you in System Settings").bold()
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("1. Open General > Login Items & Extensions.")
                Text("2. Next to Network Extensions, click the info button.")
                Text("3. Turn on Leash, then enter your password.")
            }
            Text("This window updates on its own.").foregroundStyle(.secondary)
        } buttons: {
            laterButton("Set Up Later")
            Spacer()
            openSettings
        }
    }

    private var stillWaiting: some View {
        StepBody {
            Text("Still waiting for approval").bold()
            Text(
                "Leash can't count or block until it's turned on. It's under General > Login Items & Extensions > Network Extensions."
            )
        } buttons: {
            laterButton("Later")
            Spacer()
            openSettings
        }
    }

    private var openSettings: some View {
        Button("Open System Settings") { SystemSettingsLink.openNetworkExtensions() }
            .keyboardShortcut(.defaultAction)
            .inkPill()
    }

    private var restart: some View {
        StepBody {
            Text("Restart to finish").bold()
            Text("Choose Restart from the Apple menu to finish changing the Leash extension.")
        } buttons: {
            Spacer()
            laterButton("Later")
        }
    }

    private var wrongFolder: some View {
        StepBody {
            Text("Move Leash to Applications").bold()
            Text("macOS only turns Leash on from the Applications folder. Move Leash there, then open it again.")
        } buttons: {
            Spacer()
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL]) }
                .keyboardShortcut(.defaultAction)
                .inkPill()
        }
    }

    private func failed(_ details: String) -> some View {
        StepBody {
            Text("macOS didn't turn Leash on").bold()
            Text("Try again. If your work or school manages this Mac, it may not allow apps like Leash.")
        } buttons: {
            Button("Copy Details") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(details, forType: .string)
            }
            Spacer()
            Button("Try Again") { Task { await setup.install() } }
                .keyboardShortcut(.defaultAction)
                .inkPill()
        }
    }

    private func laterButton(_ title: String) -> some View {
        Button(title, action: later).keyboardShortcut(.cancelAction)
    }
}
