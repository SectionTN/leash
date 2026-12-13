import Foundation
import SQLite3

/// Bytes for one app on one plan during the hour that starts at `hourStart`.
public struct UsageEntry: Equatable, Sendable {
    public let planID: UUID
    public let app: AppKey
    public let hourStart: Date
    public let totals: UsageTotals

    public init(planID: UUID, app: AppKey, hourStart: Date, totals: UsageTotals) {
        self.planID = planID
        self.app = app
        self.hourStart = hourStart
        self.totals = totals
    }
}

public enum UsageStoreError: Error, Equatable {
    case sqlite(code: Int32, message: String)
    /// The file was written by a later version of Leash.
    case newerSchema(Int32)
    /// The file has no usage table yet, and a reader never creates one.
    case noSchema

    /// The file isn't a database, or its pages are damaged. Other errors may pass, so the file is kept.
    var isCorruption: Bool {
        guard case .sqlite(let code, _) = self else { return false }
        return [SQLITE_NOTADB, SQLITE_CORRUPT].contains(code & 0xff)
    }
}

/// Usage per plan, app and hour in a SQLite file. Not thread safe: its owner serializes every call.
public final class UsageStore {
    static let schemaVersion: Int32 = 1

    private let db: OpaquePointer

    /// Opens or creates the file. Nil keeps everything in memory.
    public init(url: URL?) throws {
        let handle = try Self.open(
            url?.path ?? ":memory:", flags: SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_NOMUTEX)
        // The handle is stored only once the schema is ready, so deinit never closes it a second time.
        do {
            try Self.prepareSchema(handle)
        } catch {
            sqlite3_close_v2(handle)
            throw error
        }
        db = handle
    }

    /// Opens a file another connection writes, for queries only. It never creates the file, its table or its journal.
    public init(readingAt url: URL) throws {
        // Read-write without create, since a read-only open of a WAL file needs its shared memory file to exist already.
        let handle = try Self.open(url.path, flags: SQLITE_OPEN_READWRITE | SQLITE_OPEN_NOMUTEX)
        do {
            try Self.execute(handle, "PRAGMA query_only = 1")
            let version = try Self.userVersion(handle)
            guard version <= Self.schemaVersion else { throw UsageStoreError.newerSchema(version) }
            guard version == Self.schemaVersion else { throw UsageStoreError.noSchema }
        } catch {
            sqlite3_close_v2(handle)
            throw error
        }
        db = handle
    }

    deinit {
        sqlite3_close_v2(db)
    }

    /// Adds every entry in one transaction, summed into the rows already there.
    public func add(_ entries: [UsageEntry]) throws {
        guard !entries.isEmpty else { return }
        try execute("BEGIN IMMEDIATE")
        do {
            try withStatement(
                """
                INSERT INTO usage (plan, hour, app, bytes_in, bytes_out) VALUES (?, ?, ?, ?, ?)
                ON CONFLICT (plan, hour, app) DO UPDATE SET
                bytes_in = bytes_in + excluded.bytes_in, bytes_out = bytes_out + excluded.bytes_out
                """
            ) { statement in
                for entry in entries {
                    sqlite3_reset(statement)
                    bind(statement, 1, entry.planID.uuidString)
                    sqlite3_bind_int64(statement, 2, Self.seconds(entry.hourStart))
                    bind(statement, 3, try Self.text(entry.app))
                    sqlite3_bind_int64(statement, 4, max(0, entry.totals.bytesIn))
                    sqlite3_bind_int64(statement, 5, max(0, entry.totals.bytesOut))
                    guard sqlite3_step(statement) == SQLITE_DONE else { throw lastError() }
                }
            }
            try execute("COMMIT")
        } catch {
            sqlite3_exec(db, "ROLLBACK", nil, nil, nil)
            throw error
        }
    }

    /// Sums the hours that start in `[from, to)`.
    public func totals(planID: UUID, from: Date, to: Date) throws -> UsageTotals {
        try withStatement(
            "SELECT COALESCE(SUM(bytes_in), 0), COALESCE(SUM(bytes_out), 0) FROM usage WHERE plan = ? AND hour >= ? AND hour < ?"
        ) { statement in
            bindRange(statement, planID: planID, from: from, to: to)
            guard sqlite3_step(statement) == SQLITE_ROW else { throw lastError() }
            return UsageTotals(
                bytesIn: sqlite3_column_int64(statement, 0), bytesOut: sqlite3_column_int64(statement, 1))
        }
    }

    /// The same sums per app. An app key this build can't read counts as Other.
    public func perApp(planID: UUID, from: Date, to: Date) throws -> [AppKey: UsageTotals] {
        try withStatement(
            "SELECT app, SUM(bytes_in), SUM(bytes_out) FROM usage WHERE plan = ? AND hour >= ? AND hour < ? GROUP BY app"
        ) { statement in
            bindRange(statement, planID: planID, from: from, to: to)
            var result: [AppKey: UsageTotals] = [:]
            while true {
                let step = sqlite3_step(statement)
                if step == SQLITE_DONE { return result }
                guard step == SQLITE_ROW else { throw lastError() }
                let text = sqlite3_column_text(statement, 0).map { String(cString: $0) } ?? ""
                let app = (try? JSONDecoder.leash.decode(AppKey.self, from: Data(text.utf8))) ?? .other
                let row = UsageTotals(
                    bytesIn: sqlite3_column_int64(statement, 1), bytesOut: sqlite3_column_int64(statement, 2))
                let current = result[app] ?? .zero
                result[app] = UsageTotals(
                    bytesIn: current.bytesIn.saturatingAdd(row.bytesIn),
                    bytesOut: current.bytesOut.saturatingAdd(row.bytesOut))
            }
        }
    }

    /// Every app summed per hour, for the hours that start in `[from, to)`, in order. Hours with nothing saved are left out.
    public func hourly(planID: UUID, from: Date, to: Date) throws -> [HourUsage] {
        try withStatement(
            """
            SELECT hour, SUM(bytes_in), SUM(bytes_out) FROM usage
            WHERE plan = ? AND hour >= ? AND hour < ? GROUP BY hour ORDER BY hour
            """
        ) { statement in
            bindRange(statement, planID: planID, from: from, to: to)
            var hours: [HourUsage] = []
            while true {
                let step = sqlite3_step(statement)
                if step == SQLITE_DONE { return hours }
                guard step == SQLITE_ROW else { throw lastError() }
                hours.append(
                    HourUsage(
                        start: Self.date(sqlite3_column_int64(statement, 0)),
                        totals: UsageTotals(
                            bytesIn: sqlite3_column_int64(statement, 1), bytesOut: sqlite3_column_int64(statement, 2))))
            }
        }
    }

    /// The plan's earliest saved hour. Nil when nothing is saved for it.
    public func firstHour(planID: UUID) throws -> Date? {
        try withStatement("SELECT MIN(hour) FROM usage WHERE plan = ?") { statement in
            bind(statement, 1, planID.uuidString)
            guard sqlite3_step(statement) == SQLITE_ROW else { throw lastError() }
            guard sqlite3_column_type(statement, 0) != SQLITE_NULL else { return nil }
            return Self.date(sqlite3_column_int64(statement, 0))
        }
    }

    /// Runs `body` in one read transaction, so every query in it sees the same commits.
    func reading<Result>(_ body: () throws -> Result) throws -> Result {
        try execute("BEGIN")
        do {
            let result = try body()
            try execute("COMMIT")
            return result
        } catch {
            sqlite3_exec(db, "ROLLBACK", nil, nil, nil)
            throw error
        }
    }

    /// Drops the hours that start before `date`, on every plan.
    public func prune(before date: Date) throws {
        try withStatement("DELETE FROM usage WHERE hour < ?") { statement in
            sqlite3_bind_int64(statement, 1, Self.seconds(date))
            guard sqlite3_step(statement) == SQLITE_DONE else { throw lastError() }
        }
    }

    func execute(_ sql: String) throws {
        try Self.execute(db, sql)
    }

    // MARK: Helpers

    /// Opens a connection with the 1 s busy timeout. The caller closes it on any later failure.
    private static func open(_ path: String, flags: Int32) throws -> OpaquePointer {
        var handle: OpaquePointer?
        let code = sqlite3_open_v2(path, &handle, flags, nil)
        guard code == SQLITE_OK, let handle else {
            let error = UsageStoreError.sqlite(
                code: code, message: handle.map { String(cString: sqlite3_errmsg($0)) } ?? "")
            sqlite3_close_v2(handle)
            throw error
        }
        sqlite3_busy_timeout(handle, 1_000)
        return handle
    }

    private static func userVersion(_ db: OpaquePointer) throws -> Int32 {
        try withStatement(db, "PRAGMA user_version") { statement in
            guard sqlite3_step(statement) == SQLITE_ROW else { throw lastError(db) }
            return sqlite3_column_int(statement, 0)
        }
    }

    private static func prepareSchema(_ db: OpaquePointer) throws {
        try execute(db, "PRAGMA journal_mode = WAL")
        try execute(db, "PRAGMA synchronous = NORMAL")
        let version = try userVersion(db)
        guard version <= schemaVersion else { throw UsageStoreError.newerSchema(version) }
        guard version < schemaVersion else { return }
        try execute(
            db,
            """
            CREATE TABLE IF NOT EXISTS usage (
              plan TEXT NOT NULL, hour INTEGER NOT NULL, app TEXT NOT NULL,
              bytes_in INTEGER NOT NULL, bytes_out INTEGER NOT NULL,
              PRIMARY KEY (plan, hour, app)
            ) WITHOUT ROWID;
            PRAGMA user_version = \(schemaVersion);
            """)
    }

    private static func execute(_ db: OpaquePointer, _ sql: String) throws {
        guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else { throw lastError(db) }
    }

    private static func withStatement<Result>(
        _ db: OpaquePointer, _ sql: String, _ body: (OpaquePointer) throws -> Result
    ) throws -> Result {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw lastError(db)
        }
        defer { sqlite3_finalize(statement) }
        return try body(statement)
    }

    private static func lastError(_ db: OpaquePointer) -> UsageStoreError {
        .sqlite(code: sqlite3_errcode(db), message: String(cString: sqlite3_errmsg(db)))
    }

    private func withStatement<Result>(_ sql: String, _ body: (OpaquePointer) throws -> Result) throws -> Result {
        try Self.withStatement(db, sql, body)
    }

    private func bindRange(_ statement: OpaquePointer, planID: UUID, from: Date, to: Date) {
        bind(statement, 1, planID.uuidString)
        sqlite3_bind_int64(statement, 2, Self.seconds(from))
        sqlite3_bind_int64(statement, 3, Self.seconds(to))
    }

    private func bind(_ statement: OpaquePointer, _ index: Int32, _ text: String) {
        sqlite3_bind_text(statement, index, text, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
    }

    private func lastError() -> UsageStoreError {
        Self.lastError(db)
    }

    /// Whole seconds, rounded up, so a bound compares with hour starts as the dates do.
    private static func seconds(_ date: Date) -> Int64 {
        Int64(min(max(date.timeIntervalSince1970, -1e15), 1e15).rounded(.up))
    }

    private static func date(_ seconds: Int64) -> Date {
        Date(timeIntervalSince1970: TimeInterval(seconds))
    }

    private static func text(_ app: AppKey) throws -> String {
        String(decoding: try JSONEncoder.leash.encode(app), as: UTF8.self)
    }
}
