import Foundation

/// What the app may ask the filter extension over XPC. Configuration and snapshots travel as JSON.
@objc protocol LeashFilterService {
    func ping(reply: @escaping @Sendable (String) -> Void)
    /// Replies nil once applied, or why the JSON was refused.
    func setConfiguration(_ json: Data, reply: @escaping @Sendable (String?) -> Void)
    func snapshot(reply: @escaping @Sendable (Data) -> Void)
}

enum LeashIDs {
    static let appBundleID = "me.sectiontn.leash"
    static let filterBundleID = "me.sectiontn.leash.filter"
}
