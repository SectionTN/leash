/// Values per process. Past its limit it drops processes that exited, then allows twice the ones still running.
public struct ProcessCache<Key: Hashable, Value> {
    private var entries: [Key: Value] = [:]
    private var limit: Int
    private let minimumLimit: Int

    public init(limit: Int = 512) {
        self.limit = limit
        minimumLimit = limit
    }

    public var count: Int { entries.count }

    public subscript(key: Key) -> Value? { entries[key] }

    public mutating func insert(_ value: Value, for key: Key, isRunning: (Key) -> Bool) {
        entries[key] = value
        guard entries.count > limit else { return }
        entries = entries.filter { isRunning($0.key) }
        limit = max(minimumLimit, entries.count * 2)
    }
}
