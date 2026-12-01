import Foundation

/// What the app may ask the filter extension over XPC.
@objc protocol LeashFilterService {
    func ping(reply: @escaping @Sendable (String) -> Void)
}

enum LeashIDs {
    static let appBundleID = "me.sectiontn.leash"
    static let filterBundleID = "me.sectiontn.leash.filter"
}
