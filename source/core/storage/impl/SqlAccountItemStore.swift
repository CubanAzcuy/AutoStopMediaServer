import CoreStorageApi
import GRDB
import GRDBSq
import SafeDI

/// `AccountItemStore` on the app's SQLite database (AccountItem.sq).
@Instantiable(fulfillingAdditionalTypes: [AccountItemStore.self])
public final class SqlAccountItemStore: AccountItemStore, Instantiable {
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
        try await storageDatabase.writer.read { db in
            try AccountItemQueries.selectFavorites(
                base_url: account.baseUrl,
                account_id: account.accountId,
            )
            .fetchAll(db).map(\.itemId)
        }
    }

    public func setFavorite(account: AccountKey, itemId: String, favorite: Bool) async throws {
        let time = now()
        try await storageDatabase.writer.write { db in
            if favorite {
                try AccountItemQueries.addFavorite(
                    db,
                    base_url: account.baseUrl,
                    account_id: account.accountId,
                    item_id: itemId,
                    added_at: time,
                )
            } else {
                try AccountItemQueries.removeFavorite(
                    db,
                    base_url: account.baseUrl,
                    account_id: account.accountId,
                    item_id: itemId,
                )
            }
        }
    }

    public func choice(account: AccountKey, itemId: String) async throws -> StoredChoice? {
        try await storageDatabase.writer.read { db in
            try AccountItemQueries.selectChoice(
                base_url: account.baseUrl,
                account_id: account.accountId,
                item_id: itemId,
            )
            .fetchOne(db)
            .map { row in
                StoredChoice(
                    versionId: row.versionId,
                    audioId: row.audioId,
                    audioLanguage: row.audioLanguage,
                    subtitleId: row.subtitleId,
                    subtitleLanguage: row.subtitleLanguage,
                )
            }
        }
    }

    public func saveChoice(account: AccountKey, itemId: String, choice: StoredChoice) async throws {
        let time = now()
        try await storageDatabase.writer.write { db in
            try AccountItemQueries.saveChoice(
                db,
                base_url: account.baseUrl,
                account_id: account.accountId,
                item_id: itemId,
                version_id: choice.versionId,
                audio_id: choice.audioId,
                audio_language: choice.audioLanguage,
                subtitle_id: choice.subtitleId,
                subtitle_language: choice.subtitleLanguage,
                updated_at: time,
            )
        }
    }

    public func progress(account: AccountKey) async throws -> [String: StoredProgress] {
        try await storageDatabase.writer.read { db in
            let rows =
                try AccountItemQueries.selectProgress(
                    base_url: account.baseUrl,
                    account_id: account.accountId,
                )
                .fetchAll(db)
            return Dictionary(
                uniqueKeysWithValues: rows.map { row in
                    (
                        row.itemId,
                        StoredProgress(
                            itemId: row.itemId,
                            positionMs: row.positionMs,
                            played: row.played == 1,
                            updatedAtMillis: row.updatedAt,
                            watches: Int(row.playCount),
                        ),
                    )
                }
            )
        }
    }

    public func saveProgress(account: AccountKey, itemId: String, positionMs: Int64, played: Bool)
        async throws
    {
        let time = now()
        try await storageDatabase.writer.write { db in
            try AccountItemQueries.saveProgress(
                db,
                base_url: account.baseUrl,
                account_id: account.accountId,
                item_id: itemId,
                position_ms: positionMs,
                played: played ? 1 : 0,
                updated_at: time,
            )
        }
    }

    public func inProgress(account: AccountKey, limit: Int) async throws -> [StoredProgress] {
        try await storageDatabase.writer.read { db in
            try AccountItemQueries.selectInProgress(
                base_url: account.baseUrl,
                account_id: account.accountId,
                limit: Int64(limit),
            )
            .fetchAll(db)
            .map { row in
                StoredProgress(
                    itemId: row.itemId,
                    positionMs: row.positionMs,
                    played: row.played == 1,
                    updatedAtMillis: row.updatedAt,
                    watches: Int(row.playCount),
                )
            }
        }
    }

    public func addWatch(account: AccountKey, itemId: String) async throws {
        try await storageDatabase.writer.write { db in
            try AccountItemQueries.addWatch(
                db,
                base_url: account.baseUrl,
                account_id: account.accountId,
                item_id: itemId,
            )
        }
    }

    public func rewatched(account: AccountKey, limit: Int) async throws -> [String] {
        try await storageDatabase.writer.read { db in
            try AccountItemQueries.selectRewatched(
                base_url: account.baseUrl,
                account_id: account.accountId,
                limit: Int64(limit),
            )
            .fetchAll(db).map(\.itemId)
        }
    }
}
