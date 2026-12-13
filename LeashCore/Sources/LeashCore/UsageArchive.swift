import Foundation
import Synchronization

/// Whether counts reach the disk.
public enum StorageHealth: String, Codable, Sendable {
    case saved
    /// The file couldn't be opened, or the last write failed. Counts stay in memory until a write works.
    case failing
}

/// A saved count is valid until this plan receives more traffic or the extension restarts.
public struct HistoryStatus: Codable, Equatable, Sendable {
    private let opened: UUID
    fileprivate var revisions: [UUID: UUID] = [:]
    var unsavedPlans: Set<UUID> = []

    public init() {
        opened = UUID()
    }

    func revision(for planID: UUID) -> UUID? {
        unsavedPlans.contains(planID) ? nil : revisions[planID] ?? opened
    }
}

/// Holds counts in memory until a flush writes them to the store, so a restart can read today back.
public final class UsageArchive: Sendable {
    private struct Pending {
        var ledger = UsageLedger()
        var status = HistoryStatus()
    }

    private let pending = Mutex(Pending())
    /// Nil only when even an in-memory database couldn't open. The pending ledger then holds everything.
    private let store: Mutex<UsageStore?>
    private let persistent: Bool
    private let writeFailed = Atomic<Bool>(false)
    /// Cleared only by a read that works, so a write that works can't hide a damaged file.
    private let readFailed = Atomic<Bool>(false)

    /// Sets a damaged file aside. Any other failure, a newer file too, keeps the file and counts in memory.
    public init(url: URL?) {
        var opened: UsageStore?
        if let url {
            do {
                opened = try UsageStore(url: url)
            } catch let error as UsageStoreError where error.isCorruption {
                Self.setAside(url)
                opened = try? UsageStore(url: url)
            } catch {}
        }
        persistent = opened != nil
        store = Mutex(opened ?? (try? UsageStore(url: nil)))
    }

    init(store: sending UsageStore) {
        persistent = true
        self.store = Mutex(store)
    }

    public var health: StorageHealth {
        persistent && !writeFailed.load(ordering: .relaxed) && !readFailed.load(ordering: .relaxed) ? .saved : .failing
    }

    public var historyStatus: HistoryStatus { pending.withLock { $0.status } }

    /// Memory only, so the tick never waits for the disk.
    public func record(_ drained: [AppKey: UsageTotals], planID: UUID, at date: Date, calendar: Calendar) {
        guard !drained.isEmpty else { return }
        pending.withLock { buffer in
            buffer.status.unsavedPlans.insert(planID)
            for (app, bytes) in drained {
                buffer.ledger.record(
                    app: app, planID: planID, bytesIn: bytes.bytesIn, bytesOut: bytes.bytesOut, at: date,
                    calendar: calendar)
            }
        }
    }

    /// Writes what is pending in one transaction. A failed write keeps the bytes for the next flush.
    public func flush() {
        withStore { store in
            guard let store else { return }
            let batch = pending.withLock { buffer in
                let taken = buffer.ledger
                buffer.ledger = UsageLedger()
                return taken
            }
            let entries = batch.entries
            guard !entries.isEmpty else { return }
            do {
                try store.add(entries)
                let saved = batch.planIDs
                pending.withLock { buffer in
                    for id in saved { buffer.status.revisions[id] = UUID() }
                    // Another batch may have arrived during the transaction.
                    buffer.status.unsavedPlans = buffer.ledger.planIDs
                }
                writeFailed.store(false, ordering: .relaxed)
            } catch {
                pending.withLock { $0.ledger.merge(batch) }
                writeFailed.store(true, ordering: .relaxed)
            }
        }
    }

    /// Today and the period before it, from the store and what is pending. A store that can't be read throws.
    public func planDay(for plan: Plan, at date: Date, calendar: Calendar) throws -> PlanDay {
        let today = CalendarDay(date, calendar: calendar)
        let dayStart = today.start(in: calendar)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: dayStart).map(calendar.startOfDay) ?? dayStart
        let periodStart = plan.period(containing: date, calendar: calendar).start
        return try withStore { store in
            let unsaved = pending.withLock { $0.ledger }
            var counted = unsaved.totals(planID: plan.id, from: periodStart, to: dayStart).total
            var perApp = Dictionary(
                uniqueKeysWithValues: unsaved.ranking(planID: plan.id, from: dayStart, to: tomorrow).map {
                    ($0.app, $0.totals)
                })
            if let store {
                do {
                    counted = counted.saturatingAdd(
                        try store.totals(planID: plan.id, from: periodStart, to: dayStart).total)
                    for (app, saved) in try store.perApp(planID: plan.id, from: dayStart, to: tomorrow) {
                        let current = perApp[app] ?? .zero
                        perApp[app] = UsageTotals(
                            bytesIn: current.bytesIn.saturatingAdd(saved.bytesIn),
                            bytesOut: current.bytesOut.saturatingAdd(saved.bytesOut))
                    }
                    readFailed.store(false, ordering: .relaxed)
                } catch {
                    readFailed.store(true, ordering: .relaxed)
                    throw error
                }
            }
            return PlanDay(plan: plan, day: today, countedBeforeToday: counted, todayPerApp: perApp)
        }
    }

    /// Drops the hours that start before `date`, the unsaved ones too, so the next flush can't bring them back.
    public func prune(before date: Date) {
        withStore { store in
            pending.withLock {
                $0.ledger.prune(before: date)
                $0.status.unsavedPlans = $0.ledger.planIDs
            }
            do {
                try store?.prune(before: date)
            } catch {
                writeFailed.store(true, ordering: .relaxed)
            }
        }
    }

    /// Runs `body` with the store locked, so a query never sees a flush half done.
    func withStore<Result: Sendable, Failure: Error>(
        _ body: (UsageStore?) throws(Failure) -> Result
    ) throws(Failure) -> Result {
        try store.withLock { (store: inout UsageStore?) throws(Failure) -> Result in try body(store) }
    }

    private static func setAside(_ url: URL) {
        let aside = url.deletingLastPathComponent().appendingPathComponent(
            "usage-unreadable-\(Int(Date().timeIntervalSince1970)).sqlite")
        for suffix in ["", "-wal", "-shm"] {
            try? FileManager.default.moveItem(
                at: URL(fileURLWithPath: url.path + suffix), to: URL(fileURLWithPath: aside.path + suffix))
        }
    }
}
