import Foundation
import LeashCore
import Synchronization

/// Talks to the filter extension over the Mach service its Info.plist names. Plain options reach it from the
/// sandboxed app, so the connection never asks for the privileged bootstrap.
@MainActor final class FilterClient {
    enum ClientError: Error {
        case noService, unsigned, noProxy
        case refused(String)
    }

    private var connection: NSXPCConnection?
    /// True until the configuration reaches a fresh connection, or after a send the extension may have missed.
    var needsResync = true

    func ping() async throws -> String {
        try await call { service, reply in service.ping(reply: reply) }
    }

    func setConfiguration(_ configuration: FilterConfiguration) async throws {
        let json = try JSONEncoder.leash.encode(configuration)
        let refusal: String? = try await call { service, reply in service.setConfiguration(json, reply: reply) }
        if let refusal { throw ClientError.refused(refusal) }
    }

    func snapshot() async throws -> FilterSnapshot {
        let json: Data = try await call { service, reply in service.snapshot(reply: reply) }
        return try JSONDecoder.leash.decode(FilterSnapshot.self, from: json)
    }

    private func call<Value: Sendable>(
        _ body: (LeashFilterService, @escaping @Sendable (Value) -> Void) -> Void
    ) async throws -> Value {
        let connection = try currentConnection()
        return try await withCheckedThrowingContinuation { continuation in
            let once = ResumeOnce(continuation)
            let proxy = connection.remoteObjectProxyWithErrorHandler { [weak self] error in
                once.resume(throwing: error)
                Task { @MainActor in self?.drop(connection) }
            }
            guard let service = proxy as? LeashFilterService else {
                once.resume(throwing: ClientError.noProxy)
                return
            }
            body(service) { once.resume(returning: $0) }
        }
    }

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
        connection.setCodeSigningRequirement(requirement)
        connection.remoteObjectInterface = NSXPCInterface(with: LeashFilterService.self)
        connection.invalidationHandler = { [weak self] in Task { @MainActor in self?.drop(connection) } }
        connection.interruptionHandler = { [weak self] in Task { @MainActor in self?.drop(connection) } }
        connection.resume()
        self.connection = connection
        return connection
    }

    private func drop(_ connection: NSXPCConnection) {
        guard self.connection === connection else { return }
        connection.invalidate()
        self.connection = nil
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

    func resume(throwing error: any Error) {
        continuation.withLock { $0.take() }?.resume(throwing: error)
    }
}
