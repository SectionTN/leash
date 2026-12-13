/// Who opened a kept flow.
public enum FlowOwner: Hashable, Sendable {
    case app(AppKey)
    /// No app could be named. The flow has no rule and no usage, and is kept only so it can be cut.
    case unidentified
}

/// Flows the extension allowed and keeps, so it can cut them later.
public struct FlowRegistry<Flow> {
    private var entries: [FlowID: Entry] = [:]

    public init() {}

    public var count: Int { entries.count }

    /// An unidentified flow belongs to no app, so it adds none here.
    public var appsWithUncutFlows: Set<AppKey> {
        var apps: Set<AppKey> = []
        for entry in entries.values where !entry.isCut {
            if case .app(let app) = entry.owner { apps.insert(app) }
        }
        return apps
    }

    public mutating func register(_ flow: Flow, id: FlowID, owner: FlowOwner) {
        entries[id] = Entry(flow: flow, owner: owner, isCut: false)
    }

    /// Only named flows still open when the port becomes known can be linked to an app.
    public func app(for id: FlowID) -> AppKey? {
        guard case .app(let app)? = entries[id]?.owner else { return nil }
        return app
    }

    /// False when the flow was already gone, as with a repeated closed report.
    @discardableResult public mutating func remove(id: FlowID) -> Bool {
        entries.removeValue(forKey: id) != nil
    }

    /// The app's flows not cut yet, marked as cut.
    public mutating func takeUncut(for app: AppKey) -> [Flow] {
        takeUncut(of: .app(app))
    }

    /// Gives the kept unidentified flows the verdict a new one gets now: a drop returns them to cut, a pass forgets them.
    public mutating func applyUnidentified(_ verdict: Verdict) -> [Flow] {
        switch verdict {
        case .watch:
            return []
        case .pass:
            for (id, entry) in entries where entry.owner == .unidentified { entries[id] = nil }
            return []
        case .drop:
            return takeUncut(of: .unidentified)
        }
    }

    private mutating func takeUncut(of owner: FlowOwner) -> [Flow] {
        var taken: [Flow] = []
        for (id, entry) in entries where entry.owner == owner && !entry.isCut {
            entries[id]?.isCut = true
            taken.append(entry.flow)
        }
        return taken
    }

    fileprivate struct Entry {
        let flow: Flow
        let owner: FlowOwner
        var isCut: Bool
    }
}

extension FlowRegistry: Sendable where Flow: Sendable {}
extension FlowRegistry.Entry: Sendable where Flow: Sendable {}
