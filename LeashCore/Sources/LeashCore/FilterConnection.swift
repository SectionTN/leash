/// A successful installation still needs a reply from the new service and a fresh snapshot.
public struct FilterConnection: Sendable {
    public private(set) var reachable: Bool?
    public private(set) var expectedBuild: String?
    private var check: UInt64 = 0
    private var verified = false

    public init() {}

    public mutating func reset(installedBuild: String? = nil) {
        check &+= 1
        reachable = nil
        if let installedBuild { expectedBuild = installedBuild }
    }

    public mutating func beginCheck() -> UInt64 {
        check &+= 1
        verified = false
        return check
    }

    public func isCurrent(_ request: UInt64) -> Bool { request == check }

    public mutating func accepts(_ reply: String, for request: UInt64) -> Bool {
        guard isCurrent(request), let expectedBuild else { return false }
        verified = reply == "Leash Filter \(expectedBuild)"
        return verified
    }

    public mutating func finish(_ request: UInt64, reachable: Bool) -> Bool {
        guard isCurrent(request), !reachable || expectedBuild == nil || verified else { return false }
        if reachable { expectedBuild = nil }
        self.reachable = reachable
        return true
    }
}
