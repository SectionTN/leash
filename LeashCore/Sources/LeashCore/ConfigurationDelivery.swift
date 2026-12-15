/// Only the latest settings write can report success or decide whether a retry is needed.
@MainActor
public final class ConfigurationDelivery {
    public private(set) var needsResync = true
    private var revision: UInt64 = 0

    public init() {}

    public func requireResync() {
        needsResync = true
    }

    public func invalidate() {
        revision &+= 1
        needsResync = true
    }

    /// Returns false if another edit took over during connection verification or delivery.
    public func send<Channel>(
        connect: @MainActor () async throws -> Channel,
        apply: @MainActor (Channel) async throws -> Void
    ) async throws -> Bool {
        revision &+= 1
        let current = revision
        do {
            let channel = try await connect()
            guard current == revision else { return false }
            try await apply(channel)
        } catch {
            guard current == revision else { return false }
            needsResync = true
            throw error
        }
        guard current == revision else { return false }
        needsResync = false
        return true
    }
}
