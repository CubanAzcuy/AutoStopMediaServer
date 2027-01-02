import CoreBasics
import SdkApi
import SwiftMultiplatformKeyValue

// The web app's stores: a web page has no database. Everything is in IndexedDB, where one
// transaction keeps a change to several records whole and lets no other tab in between (a page over
// plain http has no Web Locks to do that with). Only this browser's id, which is read without
// waiting, and the board's style are in `localStorage`. Both are readable by any script on the
// app's origin, access tokens included, so the page's Content-Security-Policy lets no script but
// the app's own run.

/// Where the browser keeps it: `path` is the name of the IndexedDB database.
public struct DatabaseFile: Sendable {
    public static let appName = "gives.robert.hourglass"

    public var path: String

    public init(path: String) {
        self.path = path
    }

    public static func standard() throws -> DatabaseFile {
        DatabaseFile(path: appName)
    }
}

/// The names in `localStorage` (the app's prefix goes before each).
enum SmallValue: String, CaseIterable {
    case deviceId, loadingStyle
    /// Counts the changes to the records, so that other tabs hear of them.
    case recordChanges
}

/// The records that are one list or table for the whole app.
enum SharedRecord: String {
    case servers, users, pins, subAccounts, traktLinks, reports
    /// The age each review recommends, by its address: a library's ages are one read, not one per
    /// title.
    case reviewAges
    var key: [String] { [rawValue] }
}

/// The browser didn't keep it: its storage is full or switched off.
public struct StorageRefused: Error, Equatable, Sendable {
    public init() {}
}

/// Everything the stores keep: one per app. Ask for a store (e.g. `ServerStore`) rather than this.
public final class StorageDatabase: @unchecked Sendable {
    public let databaseFile: DatabaseFile
    private let small: any KeyValueStore
    private let records: any RecordStore
    /// Apart from the browser, where tests run, more than one thread asks.
    private let lock = NSLock()
    /// Goes up with every change, here or in another tab: what `observedValues` reads again on.
    private let changes = StateHolder(0)
    private var watching: [KeyValueObservation] = []

    public init(databaseFile: DatabaseFile, small: any KeyValueStore, records: any RecordStore) {
        self.databaseFile = databaseFile
        self.small = small
        self.records = records
        watching = SmallValue.allCases.map { name in
            small.observe(name.rawValue) { [weak self] in self?.changed() }
        }
    }

    /// An empty one that is gone with this object, for tests.
    public static func inMemory() throws -> StorageDatabase {
        StorageDatabase(
            databaseFile: DatabaseFile(path: ":memory:"),
            small: InMemoryKeyValueStore(),
            records: InMemoryRecordStore(),
        )
    }

    /// All of it: sign-ins, the saved library, PINs, settings.
    public func forgetEverything() async {
        try? await records.removeAll()
        lock.withLock {
            for name in SmallValue.allCases { _ = small.set(nil, forKey: name.rawValue) }
        }
        changed()
    }

    // MARK: Notes

    /// A text another part of the app keeps beside the stores. It goes with `forgetEverything`.
    public func note(_ name: String) async -> String? {
        (try? await record(["notes", name])) ?? nil
    }

    /// nil removes it.
    public func setNote(_ text: String?, _ name: String) async throws {
        if let text {
            try await changeRecord(["notes", name], empty: "") { saved in saved = text }
        } else {
            try await removeRecords(["notes", name])
        }
    }

    // MARK: Small values

    /// nil when there is none, or it can't be read.
    func value<Value: Decodable>(_ name: SmallValue, as type: Value.Type = Value.self) -> Value? {
        lock.withLock { read(name) }
    }

    /// Reads, changes and keeps `name`, as one step.
    func change<Value: Codable, Result>(
        _ name: SmallValue,
        empty: Value,
        _ change: (inout Value) throws -> Result,
    ) throws -> Result {
        let result = try lock.withLock {
            var value: Value = read(name) ?? empty
            let result = try change(&value)
            guard
                small.set(
                    String(decoding: try JSONEncoder().encode(value), as: UTF8.self),
                    forKey: name.rawValue,
                )
            else { throw StorageRefused() }
            return result
        }
        changed()
        return result
    }

    private func read<Value: Decodable>(_ name: SmallValue) -> Value? {
        small.string(forKey: name.rawValue)
            .flatMap { try? JSONDecoder().decode(Value.self, from: Data($0.utf8)) }
    }

    // MARK: Records

    func record<Value: Decodable>(_ key: [String], as type: Value.Type = Value.self) async throws
        -> Value?
    {
        try await records.value(forKey: Self.name(key))
            .flatMap { try? JSONDecoder().decode(Value.self, from: Data($0.utf8)) }
    }

    /// The value of a record that is one for the whole app.
    func value<Value: Decodable>(_ record: SharedRecord, as type: Value.Type = Value.self) async
        -> Value?
    {
        (try? await self.record(record.key)) ?? nil
    }

    /// Reads, changes and keeps the record at `key`, as one step.
    func changeRecord<Value: Codable & Sendable>(
        _ key: [String],
        empty: Value,
        _ change: @escaping @Sendable (inout Value) -> Void,
    ) async throws {
        try await write([Self.edit(key, empty: empty, change)])
    }

    /// Removes the record at `key`, and every one under it.
    func removeRecords(_ key: [String]) async throws {
        try await write([Self.removal(key)])
    }

    /// Makes all of `changes` or none, also when the page is closed half way. No two of them may
    /// touch the same record.
    func write(_ changes: [RecordChange]) async throws {
        try await records.transact(changes)
        noteRecordChange()
    }

    /// A change of the record at `key`, for `write`.
    static func edit<Value: Codable & Sendable>(
        _ key: [String],
        empty: Value,
        _ change: @escaping @Sendable (inout Value) -> Void,
    ) -> RecordChange {
        .update(name(key)) { saved in
            var value =
                saved.flatMap { try? JSONDecoder().decode(Value.self, from: Data($0.utf8)) }
                ?? empty
            change(&value)
            // Nothing in these types can fail to encode.
            return (try? JSONEncoder().encode(value)).map { String(decoding: $0, as: UTF8.self) }
                ?? saved
        }
    }

    /// The removal of the record at `key` and of every one under it, for `write`.
    static func removal(_ key: [String]) -> RecordChange {
        .remove(prefix: name(key))
    }

    /// Each part ends with a separator no address or id has, so removing a key removes only what is
    /// under it.
    private static func name(_ key: [String]) -> String {
        key.map { $0 + "\u{1F}" }.joined()
    }

    private func noteRecordChange() {
        lock.withLock {
            let count =
                small.string(forKey: SmallValue.recordChanges.rawValue).flatMap { Int($0) } ?? 0
            _ = small.set(
                String((count + 1) % 1_000_000),
                forKey: SmallValue.recordChanges.rawValue,
            )
        }
        changed()
    }

    // MARK: Watching

    private func changed() {
        changes.update { $0 = ($0 + 1) % 1_000_000 }
    }

    /// What `read` gives now, and again after each change that makes it different. Only the newest
    /// is kept for a slow reader.
    func observedValues<Value: Equatable & Sendable>(
        _ read: @escaping @Sendable () async throws -> Value
    ) -> AsyncStream<Value> {
        let ticks = changes.values
        return AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let following = Task {
                var last: Value?
                for await _ in ticks {
                    guard let now = try? await read() else { break }
                    if now != last { continuation.yield(now) }
                    last = now
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in following.cancel() }
        }
    }
}

/// The time a row is saved at, in epoch milliseconds.
@Sendable
public func currentTimeMillis() -> Int64 {
    Int64(Date().timeIntervalSince1970 * 1000)
}

/// One key of two, for a dictionary.
func joined(_ first: String, _ second: String) -> String {
    "\(first)\u{1F}\(second)"
}
