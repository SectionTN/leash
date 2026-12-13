import Foundation
import LeashCore
import SystemExtensions

/// Installs the system extension and reads whether it is on, for setup and the app's status.
@MainActor @Observable
final class ExtensionSetup: NSObject, OSSystemExtensionRequestDelegate {
    typealias Phase = ExtensionPhase

    private enum Kind {
        case properties, activation, deactivation
    }

    private(set) var phase = Phase.unknown
    /// The version macOS runs. Nil until a check finds the extension on.
    private(set) var version: BundleVersion?
    /// Nil until macOS has answered.
    var isActive: Bool? { phase == .unknown ? nil : phase == .active }
    /// The user has asked for the extension once, so setup goes back to its checklist instead of the welcome.
    var isStarted: Bool { phase != .unknown && phase != .notInstalled }
    /// An install or a removal is under way, approval included, whichever window started it.
    private(set) var isChanging = false
    @ObservationIgnored var log: (String) -> Void = { _ in }
    @ObservationIgnored private var pending: CheckedContinuation<Void, Never>?
    @ObservationIgnored private var kind = Kind.properties
    /// The request whose answer is awaited, so a late answer to an older one changes nothing.
    @ObservationIgnored private var current: OSSystemExtensionRequest?
    /// Goes up on every request, so a timeout can't end a later request than its own.
    @ObservationIgnored private var serial = 0
    @ObservationIgnored private var timeout: Task<Void, Never>?
    private static let checkTimeout = Duration.seconds(5)

    /// Asks macOS which versions of the extension it knows, so a relaunch shows the real state.
    func check() async {
        await submit(.propertiesRequest(forExtensionWithIdentifier: LeashIDs.filterBundleID, queue: .main), .properties)
    }

    /// Waits for a state check in flight instead of being refused by it.
    func install() async {
        guard !isChanging else { return log("a request is already running") }
        isChanging = true
        defer { isChanging = false }
        while pending != nil, kind == .properties { try? await Task.sleep(for: .milliseconds(100)) }
        await submit(.activationRequest(forExtensionWithIdentifier: LeashIDs.filterBundleID, queue: .main), .activation)
    }

    /// Waits for a state check in flight, as install does.
    func uninstall() async {
        guard !isChanging else { return log("a request is already running") }
        isChanging = true
        defer { isChanging = false }
        while pending != nil, kind == .properties { try? await Task.sleep(for: .milliseconds(100)) }
        await submit(
            .deactivationRequest(forExtensionWithIdentifier: LeashIDs.filterBundleID, queue: .main), .deactivation)
    }

    #if DEBUG
        /// The demo shows the extension as on. `submit` then sends macOS nothing.
        func showDemo() {
            phase = .active
            version = BundleVersion(info: Bundle.main.infoDictionary)
        }
    #endif

    /// One request at a time, so a second click can't leave the first one waiting forever.
    private func submit(_ request: OSSystemExtensionRequest, _ kind: Kind) async {
        #if DEBUG
            if Demo.isOn { return log("the demo sends macOS nothing") }
        #endif
        guard pending == nil else { return log("a request is already running") }
        self.kind = kind
        // An update keeps the running extension, so it stays active while macOS replaces it.
        if kind == .activation, phase != .active { phase = .installing }
        current = request
        serial += 1
        if kind == .properties { giveUp(on: serial, after: Self.checkTimeout) }
        await withCheckedContinuation { continuation in
            pending = continuation
            request.delegate = self
            OSSystemExtensionManager.shared.submitRequest(request)
            if kind != .properties { log("submitted \(request.identifier)") }
        }
    }

    private func finish(_ message: String?, _ next: Phase?) {
        if let message { log(message) }
        if let next { phase = next }
        pending?.resume()
        pending = nil
        current = nil
        timeout?.cancel()
        timeout = nil
    }

    /// A state check macOS never answers would hold every later request, so it ends on its own.
    private func giveUp(on request: Int, after delay: Duration) {
        timeout = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self, self.serial == request, self.pending != nil else { return }
            self.finish("extension state check got no answer", nil)
        }
    }

    private func isCurrent(_ id: ObjectIdentifier) -> Bool {
        current.map { ObjectIdentifier($0) == id } ?? false
    }

    /// A restart, a failure or a wrong folder stays on screen until the extension is really on.
    private func found(active: BundleVersion?, waiting: Bool) {
        version = active
        if active != nil { return finish(nil, .active) }
        switch phase {
        case .waitingForApproval: finish(nil, nil)
        case .needsRestart, .wrongFolder, .failed: finish(nil, nil)
        default: finish(nil, waiting ? .waitingForApproval(since: Date()) : .notInstalled)
        }
    }

    private static var embeddedVersion: BundleVersion? {
        let url = Bundle.main.bundleURL.appending(
            path: "Contents/Library/SystemExtensions/\(LeashIDs.filterBundleID).systemextension")
        return Bundle(url: url).flatMap { BundleVersion(info: $0.infoDictionary) }
    }

    nonisolated func request(
        _ request: OSSystemExtensionRequest, foundProperties properties: [OSSystemExtensionProperties]
    ) {
        let active = properties.first { $0.isEnabled && !$0.isUninstalling }
            .map { BundleVersion(short: $0.bundleShortVersion, build: $0.bundleVersion) }
        let waiting = properties.contains { $0.isAwaitingUserApproval }
        let id = ObjectIdentifier(request)
        MainActor.assumeIsolated {
            guard isCurrent(id) else { return }
            found(active: active, waiting: waiting)
        }
    }

    nonisolated func request(
        _ request: OSSystemExtensionRequest, actionForReplacingExtension existing: OSSystemExtensionProperties,
        withExtension ext: OSSystemExtensionProperties
    ) -> OSSystemExtensionRequest.ReplacementAction {
        let (old, new) = (existing.bundleVersion, ext.bundleVersion)
        MainActor.assumeIsolated { log("replacing build \(old) with \(new)") }
        return .replace
    }

    nonisolated func requestNeedsUserApproval(_ request: OSSystemExtensionRequest) {
        let id = ObjectIdentifier(request)
        MainActor.assumeIsolated {
            guard isCurrent(id) else { return }
            log("needs approval in System Settings > General > Login Items & Extensions > Network Extensions")
            if case .waitingForApproval = phase { return }
            phase = .waitingForApproval(since: Date())
        }
    }

    nonisolated func request(
        _ request: OSSystemExtensionRequest, didFinishWithResult result: OSSystemExtensionRequest.Result
    ) {
        let id = ObjectIdentifier(request)
        MainActor.assumeIsolated {
            guard isCurrent(id) else { return }
            switch (kind, result) {
            // A state check is answered by the properties it found, so finishing it changes no state.
            case (.properties, _): finish(nil, nil)
            case (.deactivation, _):
                version = nil
                finish("request completed", .notInstalled)
            case (_, .willCompleteAfterReboot): finish("request completes after reboot", .needsRestart)
            default:
                // macOS now runs the copy inside this app.
                version = Self.embeddedVersion
                finish("request completed", .active)
            }
        }
    }

    nonisolated func request(_ request: OSSystemExtensionRequest, didFailWithError error: any Error) {
        let wrongFolder = (error as? OSSystemExtensionError)?.code == .unsupportedParentBundleLocation
        let details = String(describing: error)
        let id = ObjectIdentifier(request)
        MainActor.assumeIsolated {
            guard isCurrent(id) else { return }
            switch kind {
            case .properties: finish("extension state unknown: \(details)", phase == .unknown ? .notInstalled : nil)
            case .activation: finish("request failed: \(details)", wrongFolder ? .wrongFolder : .failed(details))
            case .deactivation: finish("request failed: \(details)", nil)
            }
        }
    }
}
