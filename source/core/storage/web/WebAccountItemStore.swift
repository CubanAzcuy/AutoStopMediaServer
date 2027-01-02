import CoreStorageApi
import SafeDI

/// `AccountItemStore` in the browser: a record per account for its favourites, its picks and its
/// progress.
@Instantiable(fulfillingAdditionalTypes: [AccountItemStore.self])
public final class WebAccountItemStore: AccountItemStore, Instantiable {
    @Received let storageDatabase: StorageDatabase
    private let now: @Sendable () -> Int64

    public init(
        storageDatabase: StorageDatabase,
        now: @escaping @Sendable () -> Int64 = currentTimeMillis,
    ) {
        self.storageDatabase = storageDatabase
        self.now = now
    }

    public func favorites(account: AccountKey) async throws -> [String] {
        let added: [String: Int64] =
            try await storageDatabase.record(Self.key("favorites", account)) ?? [:]
        return added.sorted { $0.value > $1.value }.map(\.key)
    }

    public func setFavorite(account: AccountKey, itemId: String, favorite: Bool) async throws {
        let time = now()
        try await storageDatabase.changeRecord(
            Self.key("favorites", account),
            empty: [String: Int64](),
        ) { added in
            added[itemId] = favorite ? time : nil
        }
    }

    public func choice(account: AccountKey, itemId: String) async throws -> StoredChoice? {
        let choices: [String: StoredChoice] =
            try await storageDatabase.record(Self.key("choices", account)) ?? [:]
        return choices[itemId]
    }

    public func saveChoice(account: AccountKey, itemId: String, choice: StoredChoice) async throws {
        try await storageDatabase.changeRecord(
            Self.key("choices", account),
            empty: [String: StoredChoice](),
        ) { choices in
            choices[itemId] = choice
        }
    }

    public func progress(account: AccountKey) async throws -> [String: StoredProgress] {
        try await storageDatabase.record(Self.key("progress", account)) ?? [:]
    }

    public func saveProgress(account: AccountKey, itemId: String, positionMs: Int64, played: Bool)
        async throws
    {
        let time = now()
        try await storageDatabase.changeRecord(
            Self.key("progress", account),
            empty: [String: StoredProgress](),
        ) { progress in
            progress[itemId] = StoredProgress(
                itemId: itemId,
                positionMs: positionMs,
                played: played,
                updatedAtMillis: time,
                watches: progress[itemId]?.watches ?? 0,
            )
        }
    }

    public func inProgress(account: AccountKey, limit: Int) async throws -> [StoredProgress] {
        let started = try await progress(account: account).values
            .filter { !$0.played && $0.positionMs > 0 }
        return Array(started.sorted { $0.updatedAtMillis > $1.updatedAtMillis }.prefix(limit))
    }

    public func addWatch(account: AccountKey, itemId: String) async throws {
        try await storageDatabase.changeRecord(
            Self.key("progress", account),
            empty: [String: StoredProgress](),
        ) { progress in
            progress[itemId]?.watches += 1
        }
    }

    public func rewatched(account: AccountKey, limit: Int) async throws -> [String] {
        let again = try await progress(account: account).values.filter { $0.watches >= 2 }
        return again.sorted { $0.updatedAtMillis > $1.updatedAtMillis }.prefix(limit).map(\.itemId)
    }

    static func key(_ table: String, _ account: AccountKey) -> [String] {
        [table, account.baseUrl, account.accountId]
    }
}
