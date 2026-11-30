/// Flows the extension allowed and keeps, so it can cut them later.
public struct FlowRegistry<Flow> {
    private var entries: [FlowID: Entry] = [:]

    public init() {}

    public var count: Int { entries.count }

    public var appsWithUncutFlows: Set<AppKey> { Set(entries.values.lazy.filter { !$0.isCut }.map(\.app)) }

    public mutating func register(_ flow: Flow, id: FlowID, app: AppKey) {
        entries[id] = Entry(flow: flow, app: app, isCut: false)
    }

    /// False when the flow was already gone, as with a repeated closed report.
    @discardableResult public mutating func remove(id: FlowID) -> Bool {
        entries.removeValue(forKey: id) != nil
    }

    /// The app's flows not cut yet, marked as cut.
    public mutating func takeUncut(for app: AppKey) -> [Flow] {
        var taken: [Flow] = []
        for (id, entry) in entries where entry.app == app && !entry.isCut {
            entries[id]?.isCut = true
            taken.append(entry.flow)
        }
        return taken
    }

    fileprivate struct Entry {
        let flow: Flow
        let app: AppKey
        var isCut: Bool
    }
}

extension FlowRegistry: Sendable where Flow: Sendable {}
extension FlowRegistry.Entry: Sendable where Flow: Sendable {}
