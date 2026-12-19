import Foundation

/// Everything the app knows that decides its status. A nil is a question not answered yet.
public struct StatusInputs: Equatable, Sendable {
    public var extensionPhase: ExtensionPhase
    /// The filter has a saved configuration, so it was set up at least once. Nil until the filter settings are read.
    public var filterConfigured: Bool?
    public var filterEnabled: Bool
    public var reachable: Bool?
    /// The last snapshot that arrived, kept while the extension can't be reached.
    public var snapshot: FilterSnapshot?
    public var configuration: FilterConfiguration
    /// The Mac has a usable network path.
    public var connected: Bool
    /// Leash's own key, from `LeashItself.key(team:)`.
    public var leash: AppKey?

    public init(
        extensionPhase: ExtensionPhase, filterConfigured: Bool?, filterEnabled: Bool, reachable: Bool?,
        snapshot: FilterSnapshot?, configuration: FilterConfiguration, connected: Bool, leash: AppKey?
    ) {
        self.extensionPhase = extensionPhase
        self.filterConfigured = filterConfigured
        self.filterEnabled = filterEnabled
        self.reachable = reachable
        self.snapshot = snapshot
        self.configuration = configuration
        self.connected = connected
        self.leash = leash
    }
}
