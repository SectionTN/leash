/// The installed extension can differ from the copy bundled with the app during an update.
public struct FilterServiceTarget: Equatable, Sendable {
    public let name: String
    public let version: BundleVersion

    public init?(name: String, bundled: BundleVersion, active: BundleVersion?, registeredName: String? = nil) {
        guard let active, !active.short.isEmpty, !active.build.isEmpty else { return nil }
        let suffix = ".v\(bundled.short).b\(bundled.build)"
        guard name.hasSuffix(suffix), name.count > suffix.count else { return nil }
        let base = String(name.dropLast(suffix.count))
        let current = "\(base).v\(active.short).b\(active.build)"
        // Use the original shared name only when the running extension explicitly declares it.
        if registeredName == base, active != bundled {
            self.name = base
        } else {
            guard registeredName == nil || registeredName == current else { return nil }
            self.name = current
        }
        version = active
    }

    public func accepts(_ reply: String) -> Bool { reply == "Leash Filter \(version.build)" }
}
