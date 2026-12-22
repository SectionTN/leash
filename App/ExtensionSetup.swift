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

    enum RemovalFailure {
        case switchUnconfirmed, requestFailed
    }

    private(set) var phase = Phase.unknown
    /// The version macOS runs. Nil until a check finds the extension on.
    private(set) var version: BundleVersion?
    /// How replacing a working extension went. The phase stays active, since the old build keeps filtering.
    private(set) var update: ExtensionUpdateState?
    /// The request replaces an extension that works, so the filter's own status stays readable meanwhile.
    private(set) var replacesActive = false
    /// Lets a script put an older build over a newer one. The menu bar app never sets it.
    @ObservationIgnored var allowsOlder = false
    /// Set by the menu bar app: the first successful check may replace an older extension, once.
    @ObservationIgnored var updatesAtLaunch = false
    @ObservationIgnored private var found: (enabled: [BundleVersion], waiting: Bool) = ([], false)
    /// Nobody asked for this request, so the replacement callback only accepts a newer build.
    @ObservationIgnored private var isLaunchUpdate = false
    @ObservationIgnored private var refusedReplacement: BundleVersion?
    /// An update Leash stopped waiting for. macOS may still finish it, so its late answer is applied.
    @ObservationIgnored private var released: Released?

    /// Holding the request keeps its address from going to a later request.
    private struct Released {
        let request: OSSystemExtensionRequest
        let replacing: BundleVersion?
        let userStarted: Bool
        /// macOS asked for approval, as opposed to never answering.
        var awaitingApproval: Bool

        func matches(_ id: ObjectIdentifier) -> Bool { ObjectIdentifier(request) == id }
    }
    private static let updateTimeout = Duration.seconds(60)
    var isActive: Bool? { phase.isActive }
    /// The user has asked for the extension once, so setup goes back to its checklist instead of the welcome.
    var isStarted: Bool { phase != .unknown && phase != .notInstalled }
    /// An install or a removal is under way, approval included, whichever window started it.
    private(set) var isChanging = false
    @ObservationIgnored private(set) var needsRecheck = false
    @ObservationIgnored var log: (String) -> Void = { _ in }
    @ObservationIgnored var didInstall: (BundleVersion?, BundleVersion?) -> Void = { _, _ in }
    @ObservationIgnored private var replacing: BundleVersion?
    @ObservationIgnored var didFind: (BundleVersion?, String?) -> Void = { _, _ in }
    @ObservationIgnored private var pending: CheckedContinuation<Bool, Never>?
    @ObservationIgnored private var kind = Kind.properties
    /// The request whose answer is awaited, so a late answer to an older one changes nothing.
    @ObservationIgnored private var current: OSSystemExtensionRequest?
    /// Goes up on every request, so a timeout can't end a later request than its own.
    @ObservationIgnored private var serial = 0
    @ObservationIgnored private var timeout: Task<Void, Never>?
    private static let checkTimeout = Duration.seconds(5)

    /// Asks macOS which versions of the extension it knows, so a relaunch shows the real state.
    func check() async {
        guard !isChanging else { return }
        await submit(.propertiesRequest(forExtensionWithIdentifier: LeashIDs.filterBundleID, queue: .main), .properties)
    }

    /// Waits for a state check in flight instead of being refused by it.
    func install() async {
        await install(atLaunch: false)
    }

    /// Replaces an approved older extension with this app's build. A first install stays in setup.
    private func updateAtLaunch() async {
        let embedded = Self.embeddedVersion
        guard phase == .active,
            ExtensionUpdate.atLaunch(enabled: found.enabled, waiting: found.waiting, embedded: embedded)
        else { return }
        log("updating the extension from \(version.map(\.description) ?? "?") to \(embedded?.description ?? "?")")
        await install(atLaunch: true)
    }

    private func install(atLaunch: Bool) async {
        guard !isChanging else { return log("a request is already running") }
        isChanging = true
        replacesActive = phase == .active
        defer {
            isChanging = false
            isLaunchUpdate = false
            replacesActive = false
        }
        while pending != nil, kind == .properties { try? await Task.sleep(for: .milliseconds(100)) }
        if atLaunch, phase != .active { return log("skipped the update: the extension is no longer on") }
        replacing = version
        isLaunchUpdate = atLaunch
        await submit(.activationRequest(forExtensionWithIdentifier: LeashIDs.filterBundleID, queue: .main), .activation)
    }

    /// Wait for any pending check before confirming that the filter is off.
    func uninstall(confirmFilterOff: () async -> Bool) async -> RemovalFailure? {
        guard !isChanging else { return .requestFailed }
        isChanging = true
        defer { isChanging = false }
        while pending != nil, kind == .properties { try? await Task.sleep(for: .milliseconds(100)) }
        guard await confirmFilterOff() else { return .switchUnconfirmed }
        let accepted = await submit(
            .deactivationRequest(forExtensionWithIdentifier: LeashIDs.filterBundleID, queue: .main), .deactivation)
        return accepted ? nil : .requestFailed
    }

    #if DEBUG
        /// The demo shows the extension as on, except on a first launch. `submit` then sends macOS nothing.
        func showDemo() {
            guard Demo.state != .firstUse else {
                phase = .notInstalled
                return
            }
            phase = .active
            version = BundleVersion(info: Bundle.main.infoDictionary)
        }
    #endif

    /// One request at a time, so a second click can't leave the first one waiting forever.
    @discardableResult private func submit(_ request: OSSystemExtensionRequest, _ kind: Kind) async -> Bool {
        #if DEBUG
            if Demo.isOn {
                log("the demo sends macOS nothing")
                return false
            }
        #endif
        guard pending == nil else {
            log("a request is already running")
            return false
        }
        self.kind = kind
        // An update keeps the running extension, so it stays active while macOS replaces it.
        replacesActive = kind == .activation && phase == .active
        refusedReplacement = nil
        // A new activation supersedes one Leash stopped waiting for.
        if kind == .activation { released = nil }
        if replacesActive, let next = Self.embeddedVersion { update = .updating(next) }
        if kind == .activation, phase != .active { phase = .installing }
        current = request
        serial += 1
        if kind == .properties { giveUp(on: serial, after: Self.checkTimeout) }
        if replacesActive { stopWaiting(on: serial, after: Self.updateTimeout) }
        return await withCheckedContinuation { continuation in
            pending = continuation
            request.delegate = self
            OSSystemExtensionManager.shared.submitRequest(request)
            if kind != .properties { log("submitted \(request.identifier)") }
        }
    }

    private func failedCheck(_ message: String, wrongFolder: Bool = false) {
        finish(message, phase.afterCheckFailure(wrongFolder: wrongFolder), succeeded: false)
    }

    private func finish(_ message: String?, _ next: Phase?, succeeded: Bool = true) {
        if kind == .properties { needsRecheck = !succeeded }
        if let message { log(message) }
        if let next { phase = next }
        pending?.resume(returning: succeeded)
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
            self.failedCheck("extension state check got no answer")
        }
    }

    /// The old build keeps filtering, so an update macOS never answers stops holding setup after a while.
    private func stopWaiting(on request: Int, after delay: Duration) {
        timeout = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self, self.serial == request, self.pending != nil else { return }
            self.release(.failed("no answer", wrongFolder: false), "the update got no answer", awaitingApproval: false)
        }
    }

    /// Lets go of an update that replaces a working extension. Its late answer still lands in `finishReleased`.
    private func release(_ outcome: ActivationOutcome, _ message: String, awaitingApproval: Bool) {
        if let current {
            released = Released(
                request: current, replacing: replacing, userStarted: !isLaunchUpdate, awaitingApproval: awaitingApproval
            )
        }
        conclude(outcome, message, succeeded: false)
    }

    /// macOS finished an update after Leash stopped waiting: after an approval, or past the timeout.
    private func finishReleased(_ id: ObjectIdentifier, _ outcome: ActivationOutcome) {
        guard let released, released.matches(id) else { return }
        self.released = nil
        needsRecheck = true
        switch outcome {
        case .completed:
            version = Self.embeddedVersion
            update = nil
            phase = .active
            didInstall(version, released.replacing)
            log("the update finished after Leash stopped waiting")
        case .afterReboot:
            update = .needsRestart
            log("the update completes after reboot")
        default:
            log("the update Leash stopped waiting for ended without installing")
        }
    }

    private func isCurrent(_ id: ObjectIdentifier) -> Bool {
        current.map { ObjectIdentifier($0) == id } ?? false
    }

    private static var embeddedVersion: BundleVersion? {
        let url = Bundle.main.bundleURL.appending(
            path: "Contents/Library/SystemExtensions/\(LeashIDs.filterBundleID).systemextension")
        return Bundle(url: url).flatMap { BundleVersion(info: $0.infoDictionary) }
    }

    nonisolated func request(
        _ request: OSSystemExtensionRequest, foundProperties properties: [OSSystemExtensionProperties]
    ) {
        let enabled = properties.filter { $0.isEnabled && !$0.isUninstalling }
        let count = enabled.count
        let installed = count == 1 ? enabled.first : nil
        let active = installed.map { BundleVersion(short: $0.bundleShortVersion, build: $0.bundleVersion) }
        let service: String? = installed.flatMap { item in
            guard let info = Bundle(url: item.url)?.infoDictionary,
                info["CFBundleIdentifier"] as? String == LeashIDs.filterBundleID,
                BundleVersion(info: info) == active,
                let provider = info["NetworkExtension"] as? [String: Any]
            else { return nil }
            return provider["NEMachServiceName"] as? String
        }
        let waiting = properties.contains { $0.isAwaitingUserApproval }
        let versions = enabled.map { BundleVersion(short: $0.bundleShortVersion, build: $0.bundleVersion) }
        let id = ObjectIdentifier(request)
        MainActor.assumeIsolated {
            guard isCurrent(id) else { return }
            found = (versions, waiting)
            guard let next = phase.afterCheck(enabledCount: count, waiting: waiting, now: Date()) else {
                return failedCheck("multiple extension builds are enabled")
            }
            version = active
            if active == nil || active == Self.embeddedVersion { released = nil }
            update = ExtensionUpdateState.afterCheck(
                update, installed: active, embedded: Self.embeddedVersion,
                waiting: waiting || released?.awaitingApproval == true)
            didFind(active, service)
            finish(nil, next)
            // Once per launch, so two copies of Leash never take turns replacing each other's build.
            guard updatesAtLaunch else { return }
            updatesAtLaunch = false
            Task { @MainActor [weak self] in await self?.updateAtLaunch() }
        }
    }

    /// Applies how an activation ended. Replacing a working extension reports beside its phase.
    private func conclude(_ outcome: ActivationOutcome, _ message: String, succeeded: Bool) {
        let result = phase.after(
            outcome, replacingActive: replacesActive, embedded: Self.embeddedVersion, now: Date())
        update = result.update
        finish(message, result.phase, succeeded: succeeded)
    }

    /// macOS kept the extension this copy declined to replace, so it still runs.
    private func keepRefused(_ kept: BundleVersion) {
        version = kept
        conclude(.refused(kept: kept), "kept the installed extension", succeeded: false)
    }

    nonisolated func request(
        _ request: OSSystemExtensionRequest, actionForReplacingExtension existing: OSSystemExtensionProperties,
        withExtension ext: OSSystemExtensionProperties
    ) -> OSSystemExtensionRequest.ReplacementAction {
        let id = ObjectIdentifier(request)
        let previous = BundleVersion(short: existing.bundleShortVersion, build: existing.bundleVersion)
        let new = BundleVersion(short: ext.bundleShortVersion, build: ext.bundleVersion)
        return MainActor.assumeIsolated {
            let late = released.flatMap { $0.matches(id) ? $0 : nil }
            let allowed = ExtensionUpdate.allowsReplacement(
                of: previous, with: new, userStarted: late?.userStarted ?? !isLaunchUpdate, allowOlder: allowsOlder)
            // A refused late update ends without installing, and the next check shows what macOS kept.
            if late != nil, !allowed {
                released = nil
                needsRecheck = true
            }
            guard isCurrent(id) else { return allowed ? .replace : .cancel }
            if allowed {
                replacing = previous
                log("replacing build \(previous.build) with \(new.build)")
            } else {
                refusedReplacement = previous
                log("kept build \(previous.build) instead of \(new.build)")
            }
            return allowed ? .replace : .cancel
        }
    }

    nonisolated func requestNeedsUserApproval(_ request: OSSystemExtensionRequest) {
        let id = ObjectIdentifier(request)
        MainActor.assumeIsolated {
            if released?.matches(id) == true {
                released?.awaitingApproval = true
                update = .waitingForApproval
            }
            guard isCurrent(id) else { return }
            log("needs approval in System Settings > General > Login Items & Extensions > Network Extensions")
            // The old build keeps filtering, so the request lets go and a later check sees the approval.
            if replacesActive {
                return release(.needsApproval, "the update waits for approval", awaitingApproval: true)
            }
            let result = phase.after(.needsApproval, replacingActive: false, embedded: nil, now: Date())
            if let next = result.phase { phase = next }
        }
    }

    nonisolated func request(
        _ request: OSSystemExtensionRequest, didFinishWithResult result: OSSystemExtensionRequest.Result
    ) {
        let id = ObjectIdentifier(request)
        MainActor.assumeIsolated {
            guard isCurrent(id) else {
                return finishReleased(id, result == .willCompleteAfterReboot ? .afterReboot : .completed)
            }
            switch (kind, result) {
            // A state check is answered by the properties it found, so finishing it changes no state.
            case (.properties, _): failedCheck("no extension properties received")
            case (.deactivation, .willCompleteAfterReboot): finish("request completes after reboot", .needsRestart)
            case (.deactivation, _):
                version = nil
                update = nil
                finish("request completed", .notInstalled)
            case (.activation, let result):
                if let kept = refusedReplacement { return keepRefused(kept) }
                if result == .willCompleteAfterReboot {
                    return conclude(.afterReboot, "request completes after reboot", succeeded: true)
                }
                version = Self.embeddedVersion
                didInstall(version, replacing)
                conclude(.completed, "request completed", succeeded: true)
            }
        }
    }

    nonisolated func request(_ request: OSSystemExtensionRequest, didFailWithError error: any Error) {
        let wrongFolder = (error as? OSSystemExtensionError)?.code == .unsupportedParentBundleLocation
        let details = String(describing: error)
        let id = ObjectIdentifier(request)
        MainActor.assumeIsolated {
            guard isCurrent(id) else { return finishReleased(id, .failed(details, wrongFolder: wrongFolder)) }
            switch kind {
            case .properties:
                failedCheck("extension state unknown: \(details)", wrongFolder: wrongFolder)
            case .activation:
                if let kept = refusedReplacement { return keepRefused(kept) }
                conclude(.failed(details, wrongFolder: wrongFolder), "request failed: \(details)", succeeded: false)
            case .deactivation: finish("request failed: \(details)", nil, succeeded: false)
            }
        }
    }
}
