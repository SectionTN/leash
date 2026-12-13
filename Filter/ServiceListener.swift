import Foundation
import LeashCore
import os

private let logger = Logger(subsystem: "me.sectiontn.leash", category: "service")

/// Serves the app over the extension's Mach service, only to the Leash app signed by the same team.
final class ServiceListener: NSObject, NSXPCListenerDelegate, @unchecked Sendable {
    static let shared = ServiceListener()
    private var listener: NSXPCListener?

    func start() {
        let networkExtension = Bundle.main.object(forInfoDictionaryKey: "NetworkExtension") as? [String: Any]
        guard let name = networkExtension?["NEMachServiceName"] as? String else {
            logger.error("no Mach service name in Info.plist")
            return
        }
        guard let requirement = CodeSigning.requirement(identifier: LeashIDs.appBundleID) else {
            logger.error("unsigned extension: refusing every client")
            return
        }
        let listener = NSXPCListener(machServiceName: name)
        listener.setConnectionCodeSigningRequirement(requirement)
        listener.delegate = self
        listener.resume()
        self.listener = listener
    }

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        connection.exportedInterface = NSXPCInterface(with: LeashFilterService.self)
        connection.exportedObject = FilterService()
        connection.resume()
        return true
    }
}

final class FilterService: NSObject, LeashFilterService {
    func ping(reply: @escaping @Sendable (String) -> Void) {
        reply("Leash Filter \(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?")")
    }

    func setConfiguration(_ json: Data, reply: @escaping @Sendable (String?) -> Void) {
        do {
            Engine.shared.apply(try JSONDecoder.leash.decode(FilterConfiguration.self, from: json))
            reply(nil)
        } catch {
            reply("the configuration doesn't decode: \(error)")
        }
    }

    func snapshot(reply: @escaping @Sendable (Data) -> Void) {
        reply((try? JSONEncoder.leash.encode(Engine.shared.snapshot())) ?? Data())
    }

    /// Every failure is a reason in the reply, since a trap here would stop the filter.
    func history(_ request: Data, reply: @escaping @Sendable (Data?, String?) -> Void) {
        let answer = HistoryAnswer(to: request) { try Engine.shared.history($0) }
        reply(answer.history, answer.refusal)
    }
}
