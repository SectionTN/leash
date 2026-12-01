import AppKit
import LeashCore
import NetworkExtension
import SystemExtensions

/// Installs the system extension and turns the filter on and off.
@MainActor @Observable
final class FilterControl: NSObject, OSSystemExtensionRequestDelegate {
    var status = "Idle"
    let client = FilterClient()
    @ObservationIgnored private var pending: CheckedContinuation<Void, Never>?

    /// Runs the arguments scripts/dev.sh passes, in order, and quits after --quit.
    func runArguments(_ arguments: [String]) async {
        var remaining = arguments.dropFirst().makeIterator()
        while let argument = remaining.next() {
            switch argument {
            case "--activate": await activate()
            case "--deactivate":
                await submit(.deactivationRequest(forExtensionWithIdentifier: LeashIDs.filterBundleID, queue: .main))
            case "--enable": await setEnabled(true)
            case "--disable": await setEnabled(false)
            case "--ping": await ping()
            case "--packets": await setPacketFiltering(remaining.next() == "on")
            case "--configure-json": await configure(json: remaining.next() ?? "")
            case "--snapshot": await printSnapshot()
            default: break
            }
        }
        if arguments.contains("--quit") { NSApplication.shared.terminate(nil) }
    }

    func activate() async {
        await submit(.activationRequest(forExtensionWithIdentifier: LeashIDs.filterBundleID, queue: .main))
    }

    func setEnabled(_ enabled: Bool) async {
        let manager = NEFilterManager.shared()
        do {
            try await manager.loadFromPreferences()
            if enabled {
                let configuration = NEFilterProviderConfiguration()
                configuration.filterSockets = true
                configuration.filterPackets = false
                configuration.filterDataProviderBundleIdentifier = LeashIDs.filterBundleID
                manager.providerConfiguration = configuration
                manager.localizedDescription = "Leash"
            }
            manager.isEnabled = enabled
            try await manager.saveToPreferences()
            say(enabled ? "filter enabled" : "filter disabled")
        } catch {
            say("filter \(enabled ? "enable" : "disable") failed: \(error)")
        }
    }

    /// Saves `filterPackets` only when it changes, so joining the same network twice costs nothing.
    func setPacketFiltering(_ on: Bool) async {
        let manager = NEFilterManager.shared()
        do {
            try await manager.loadFromPreferences()
            guard let configuration = manager.providerConfiguration, configuration.filterPackets != on else { return }
            configuration.filterPackets = on
            configuration.filterPacketProviderBundleIdentifier = on ? LeashIDs.filterBundleID : nil
            manager.providerConfiguration = configuration
            try await manager.saveToPreferences()
            say(on ? "packet counting on" : "packet counting off")
        } catch {
            say("packet counting switch failed: \(error)")
        }
    }

    func ping() async {
        do {
            say("ping: \(try await client.ping())")
        } catch {
            say("ping failed: \(error)")
        }
    }

    func configure(json: String) async {
        do {
            try await client.setConfiguration(JSONDecoder.leash.decode(FilterConfiguration.self, from: Data(json.utf8)))
            say("configuration applied")
        } catch {
            say("configuration failed: \(error)")
        }
    }

    func printSnapshot() async {
        do {
            let json = try JSONEncoder.leash.encode(try await client.snapshot())
            say("snapshot \(String(decoding: json, as: UTF8.self))")
        } catch {
            say("snapshot failed: \(error)")
        }
    }

    private func submit(_ request: OSSystemExtensionRequest) async {
        await withCheckedContinuation { continuation in
            pending = continuation
            request.delegate = self
            OSSystemExtensionManager.shared.submitRequest(request)
            say("submitted \(request.identifier)")
        }
    }

    private func finish(_ message: String) {
        say(message)
        pending?.resume()
        pending = nil
    }

    private func say(_ message: String) {
        status = message
        FileHandle.standardError.write(Data("leash: \(message)\n".utf8))
    }

    nonisolated func request(
        _ request: OSSystemExtensionRequest, actionForReplacingExtension existing: OSSystemExtensionProperties,
        withExtension ext: OSSystemExtensionProperties
    ) -> OSSystemExtensionRequest.ReplacementAction {
        let (old, new) = (existing.bundleVersion, ext.bundleVersion)
        MainActor.assumeIsolated { say("replacing build \(old) with \(new)") }
        return .replace
    }

    nonisolated func requestNeedsUserApproval(_ request: OSSystemExtensionRequest) {
        MainActor.assumeIsolated {
            say("needs approval in System Settings > General > Login Items & Extensions > Network Extensions")
        }
    }

    nonisolated func request(
        _ request: OSSystemExtensionRequest, didFinishWithResult result: OSSystemExtensionRequest.Result
    ) {
        MainActor.assumeIsolated {
            finish(result == .completed ? "request completed" : "request completes after reboot")
        }
    }

    nonisolated func request(_ request: OSSystemExtensionRequest, didFailWithError error: any Error) {
        MainActor.assumeIsolated { finish("request failed: \(error)") }
    }
}
