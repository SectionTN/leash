import Foundation

/// What the app may ask the filter extension over XPC. Configuration and snapshots travel as JSON.
@objc protocol LeashFilterService {
    func ping(reply: @escaping @Sendable (String) -> Void)
    /// Replies nil once applied, or why the JSON was refused.
    func setConfiguration(_ json: Data, reply: @escaping @Sendable (String?) -> Void)
    func snapshot(reply: @escaping @Sendable (Data) -> Void)
    /// Replies a plan's saved usage as JSON, or nil and why. Only an extension that reports service version 2 has it.
    func history(_ request: Data, reply: @escaping @Sendable (Data?, String?) -> Void)
}

enum LeashIDs {
    static let appBundleID = "me.sectiontn.leash"
    static let filterBundleID = "me.sectiontn.leash.filter"
}
