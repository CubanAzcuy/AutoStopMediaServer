import CoreStorageApi
import GRDB
import GRDBSq
import SafeDI

/// `TraktLinkStore` on the app's SQLite database (TraktLink.sq).
@Instantiable(fulfillingAdditionalTypes: [TraktLinkStore.self])
public final class SqlTraktLinkStore: TraktLinkStore, Instantiable {
    @Received let storageDatabase: StorageDatabase

    public init(storageDatabase: StorageDatabase) {
        self.storageDatabase = storageDatabase
    }

    public func link(account: AccountKey) -> AsyncStream<StoredTraktLink?> {
        storageDatabase.observedValues { db in
            try TraktLinkQueries.selectLink(
                base_url: account.baseUrl,
                account_id: account.accountId,
            )
            .fetchOne(db)
            .map { row in
                StoredTraktLink(
                    username: row.username,
                    accessToken: row.accessToken,
                    refreshToken: row.refreshToken,
                    expiresAtMillis: row.expiresAtMs,
                )
            }
        }
    }

    public func save(account: AccountKey, link: StoredTraktLink) async throws {
        try await storageDatabase.writer.write { db in
            try TraktLinkQueries.saveLink(
                db,
                base_url: account.baseUrl,
                account_id: account.accountId,
                username: link.username,
                access_token: link.accessToken,
                refresh_token: link.refreshToken,
                expires_at_ms: link.expiresAtMillis,
            )
        }
    }

    public func remove(account: AccountKey) async throws {
        try await storageDatabase.writer.write { db in
            try TraktLinkQueries.removeLink(
                db,
                base_url: account.baseUrl,
                account_id: account.accountId,
            )
        }
    }
}
