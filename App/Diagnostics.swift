import Foundation
import LeashCore

extension Diagnostics {
    /// What Copy Diagnostics puts on the pasteboard, read from the app's live state.
    @MainActor static func text(control: FilterControl, full: Bool) -> String {
        let facts = Facts(
            app: BundleVersion(info: Bundle.main.infoDictionary), phase: control.setup.phase,
            extensionVersion: control.setup.version, filterConfigured: control.filterConfigured,
            filterEnabled: control.filterEnabled, reachable: control.reachable, snapshot: control.snapshot,
            lastMessage: control.lastMessage)
        return full ? text(facts, home: userHome) : summary(facts)
    }

    /// The real home folder. The sandbox's own home sits inside it, so hiding this hides both.
    private static var userHome: String {
        guard let entry = getpwuid(getuid()), let directory = entry.pointee.pw_dir else {
            return "/Users/\(NSUserName())"
        }
        return String(cString: directory)
    }
}
