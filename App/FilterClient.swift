import Foundation
import LeashCore
import Synchronization

/// Talks to the filter extension over the Mach service its Info.plist names. Plain options reach it from the
/// sandboxed app, so the connection never asks for the privileged bootstrap.
@MainActor final class FilterClient {
    enum ClientError: Error {
        case noService, unsigned, noProxy, timedOut
        case refused(String)
    }

    private var connection: NSXPCConnection?
    /// Numbers each connection, so a late handler from an old one never drops a newer one at the same address.
    private(set) var generation: UInt64 = 0
    /// True until the configuration reaches a fresh connection, or after a send the extension may have missed.
    var needsResync = true

    func ping() async throws -> String {
        try await call { service, reply in service.ping(reply: reply) }
    }

    func setConfiguration(_ configuration: FilterConfiguration) async throws {
        let json = try JSONEncoder.leash.encode(configuration)
        let refusal: String? = try await call { service, reply in service.setConfiguration(json, reply: reply) }
        if let refusal { throw ClientError.refused(refusal) }
        needsResync = false
    }

    func snapshot() async throws -> FilterSnapshot {
        let json: Data = try await call { service, reply in service.snapshot(reply: reply) }
        return try JSONDecoder.leash.decode(FilterSnapshot.self, from: json)
    }

    /// Throws `refused` with the extension's reason. Only for an extension that reports service version 2.
    func history(_ request: HistoryRequest) async throws -> UsageHistory {
        let json = try JSONEncoder.leash.encode(request)
        let answer: (history: Data?, refusal: String?) = try await call { service, reply in
            service.history(json) { history, refusal in reply((history, refusal)) }
        }
        guard let history = answer.history else { throw ClientError.refused(answer.refusal ?? "no reason given") }
        return try JSONDecoder.leash.decode(UsageHistory.self, from: history)
    }

    private func call<Value: Sendable>(
        _ body: (LeashFilterService, @escaping @Sendable (Value) -> Void) -> Void
    ) async throws -> Value {
        let connection = try currentConnection()
        let id = generation
        let value: Value = try await withCheckedThrowingContinuation { continuation in
            let once = ResumeOnce(continuation)
            let proxy = connection.remoteObjectProxyWithErrorHandler { @Sendable [weak self] error in
                once.resume(throwing: error)
                Task { @MainActor in self?.drop(id) }
            }
            guard let service = proxy as? LeashFilterService else {
                once.resume(throwing: ClientError.noProxy)
                return
            }
            // A hung extension would stop every later call, so the call gives up and the next one reconnects.
            let timeout = Task { @MainActor [weak self] in
                try? await Task.sleep(for: Self.timeout)
                guard !Task.isCancelled, once.resume(throwing: ClientError.timedOut) else { return }
                self?.drop(id)
            }
            body(service) { value in
                once.resume(returning: value)
                timeout.cancel()
            }
        }
        guard self.connection === connection, generation == id else { throw ClientError.noService }
        return value
    }

    private static let timeout = Duration.seconds(5)

    private func currentConnection() throws -> NSXPCConnection {
        if let connection { return connection }
        let path = "Contents/Library/SystemExtensions/\(LeashIDs.filterBundleID).systemextension"
        let networkExtension =
            Bundle(url: Bundle.main.bundleURL.appendingPathComponent(path))?
            .object(forInfoDictionaryKey: "NetworkExtension") as? [String: Any]
        guard let name = networkExtension?["NEMachServiceName"] as? String else { throw ClientError.noService }
        guard let requirement = CodeSigning.requirement(identifier: LeashIDs.filterBundleID) else {
            throw ClientError.unsigned
        }
        let connection = NSXPCConnection(machServiceName: name, options: [])
        generation &+= 1
        connection.setCodeSigningRequirement(requirement)
        connection.remoteObjectInterface = NSXPCInterface(with: LeashFilterService.self)
        // XPC runs its handlers on its own queue, so they are Sendable and hop to the main actor.
        let id = generation
        connection.invalidationHandler = { @Sendable [weak self] in Task { @MainActor in self?.drop(id) } }
        connection.interruptionHandler = { @Sendable [weak self] in Task { @MainActor in self?.drop(id) } }
        connection.resume()
        self.connection = connection
        return connection
    }

    private func drop(_ id: UInt64) {
        guard let connection, id == generation else { return }
        connection.invalidate()
        self.connection = nil
        needsResync = true
    }

    func reconnect() {
        drop(generation)
        needsResync = true
    }
}

/// XPC can call both the reply and the error handler, so only the first one resumes.
private final class ResumeOnce<Value: Sendable>: Sendable {
    private let continuation: Mutex<CheckedContinuation<Value, any Error>?>

    init(_ continuation: CheckedContinuation<Value, any Error>) {
        self.continuation = Mutex(continuation)
    }

    func resume(returning value: Value) {
        continuation.withLock { $0.take() }?.resume(returning: value)
    }

    /// True when this call resumed the continuation.
    @discardableResult func resume(throwing error: any Error) -> Bool {
        guard let continuation = continuation.withLock({ $0.take() }) else { return false }
        continuation.resume(throwing: error)
        return true
    }
}
