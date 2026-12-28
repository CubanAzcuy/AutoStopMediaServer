import Foundation
import IntegrationsCommonSenseApi
import SwiftMultiplatformStorage

/// Where the unfinished lookups are noted, by work name, so that a sync cut off (the app closed) carries on with its run instead of starting
/// (and paying for) another.
public protocol CommonSenseRunStore: Sendable {
    func record(work: String) async -> String?

    /// Nil removes it.
    func setRecord(_ record: String?, work: String) async throws
}

/// Kept only while the app runs.
public actor InMemoryCommonSenseRunStore: CommonSenseRunStore {
    private var records: [String: String] = [:]

    public init() {}

    public func record(work: String) -> String? { records[work] }
    public func setRecord(_ record: String?, work: String) { records[work] = record }
}

/// In a preferences file at `path` (the app's data folder).
public struct PreferencesCommonSenseRunStore: CommonSenseRunStore {
    private let path: String

    public init(path: String) {
        self.path = path
    }

    public func record(work: String) async -> String? {
        (try? PreferencesStore.open(path))?.data[stringPreferencesKey(work)]
    }

    public func setRecord(_ record: String?, work: String) async throws {
        try await PreferencesStore.open(path).edit { preferences in preferences[stringPreferencesKey(work)] = record }
    }
}

/// A lookup under way: the run, how many titles or pages it was asked about, and whether it has been seen finished (one more check follows).
struct LookupRun: Codable, Equatable {
    var lookup: CommonSenseLookup
    var asked: Int
    var sawFinished = false
}

/// Where a sync is: searching by title, gathering candidate pages for what the search missed, or reading those pages.
enum SyncStage: Codable, Equatable {
    case titles(LookupRun)
    case candidates
    case pages(LookupRun)
}

/// A sync under way: its `stage`, with `rated` of `total` titles rated so far.
struct SavedSync: Codable, Equatable {
    var stage: SyncStage
    var rated: Int
    var total: Int
}

/// A page being read by hand.
struct SavedPage: Codable, Equatable {
    var address: String
    var run: LookupRun
}

/// The records in `store`, typed. One that can't be saved only costs a second run after a restart.
struct StartedRuns: Sendable {
    let store: any CommonSenseRunStore

    func read<Record: Decodable>(_ work: String, as type: Record.Type) async -> Record? {
        guard let record = await store.record(work: work) else { return nil }
        return try? JSONDecoder().decode(type, from: Data(record.utf8))
    }

    func save<Record: Encodable>(_ record: Record, work: String) async {
        guard let data = try? JSONEncoder().encode(record) else { return }
        try? await store.setRecord(String(decoding: data, as: UTF8.self), work: work)
    }

    func forget(_ work: String) async {
        try? await store.setRecord(nil, work: work)
    }
}
