import CoreStorageApi
import GRDB
import GRDBSq
import SafeDI

/// `AccountLockStore` on the app's SQLite database (AccountLock.sq).
@Instantiable(fulfillingAdditionalTypes: [AccountLockStore.self])
public final class SqlAccountLockStore: AccountLockStore, Instantiable {
    /// A sub account's id in `AccountKey`: 'sub:<id>'.
    private static let subAccountPrefix = "sub:"

    @Received let storageDatabase: StorageDatabase
    private let now: @Sendable () -> Int64

    public init(
        storageDatabase: StorageDatabase,
        now: @escaping @Sendable () -> Int64 = currentTimeMillis,
    ) {
        self.storageDatabase = storageDatabase
        self.now = now
    }

    public func savePin(baseUrl: String, userId: String, pin: StoredPin) async throws {
        let time = now()
        try await storageDatabase.writer.write { db in
            try AccountLockQueries.setPin(
                db,
                base_url: baseUrl,
                user_id: userId,
                pin_hash: pin.hash,
                pin_salt: pin.salt,
                set_at: time,
            )
        }
    }

    public func pin(baseUrl: String, userId: String) async throws -> StoredPin? {
        try await storageDatabase.writer.read { db in
            try AccountLockQueries.selectPin(base_url: baseUrl, user_id: userId).fetchOne(db)
                .map { row in
                    StoredPin(hash: row.pinHash, salt: row.pinSalt)
                }
        }
    }

    public func subAccounts(baseUrl: String, parentUserId: String) async throws
        -> [StoredSubAccount]
    {
        try await storageDatabase.writer.read { db in
            try AccountLockQueries.selectSubAccounts(
                base_url: baseUrl,
                parent_user_id: parentUserId,
            )
            .fetchAll(db)
            .map { row in
                StoredSubAccount(
                    id: row.id,
                    baseUrl: row.baseUrl,
                    parentUserId: row.parentUserId,
                    name: row.name,
                    maxAge: row.maxAge.map { Int($0) },
                    pin: StoredPin(hash: row.pinHash, salt: row.pinSalt),
                    createdAtMillis: row.createdAt,
                    lastUsedAtMillis: row.lastUsedAt,
                    look: row.mode,
                    timed: row.timed != 0,
                )
            }
        }
    }

    public func subAccount(id: String) async throws -> StoredSubAccount? {
        try await storageDatabase.writer.read { db in
            try AccountLockQueries.selectSubAccount(id: id).fetchOne(db)
                .map { row in
                    StoredSubAccount(
                        id: row.id,
                        baseUrl: row.baseUrl,
                        parentUserId: row.parentUserId,
                        name: row.name,
                        maxAge: row.maxAge.map { Int($0) },
                        pin: StoredPin(hash: row.pinHash, salt: row.pinSalt),
                        createdAtMillis: row.createdAt,
                        lastUsedAtMillis: row.lastUsedAt,
                        look: row.mode,
                        timed: row.timed != 0,
                    )
                }
        }
    }

    public func insertSubAccount(_ account: StoredSubAccount) async throws {
        try await storageDatabase.writer.write { db in
            try AccountLockQueries.insertSubAccount(
                db,
                id: account.id,
                base_url: account.baseUrl,
                parent_user_id: account.parentUserId,
                name: account.name,
                max_age: account.maxAge.map { Int64($0) },
                pin_hash: account.pin.hash,
                pin_salt: account.pin.salt,
                created_at: account.createdAtMillis,
                last_used_at: account.lastUsedAtMillis,
                mode: account.look,
                timed: account.timed ? 1 : 0,
            )
        }
    }

    public func setMaxAge(id: String, maxAge: Int?) async throws {
        try await storageDatabase.writer.write { db in
            try AccountLockQueries.setMaxAge(db, max_age: maxAge.map { Int64($0) }, id: id)
        }
    }

    public func setLook(id: String, look: String) async throws {
        try await storageDatabase.writer.write { db in
            try AccountLockQueries.setLook(db, mode: look, id: id)
        }
    }

    public func setTimed(id: String, timed: Bool) async throws {
        try await storageDatabase.writer.write { db in
            try AccountLockQueries.setTimed(db, timed: timed ? 1 : 0, id: id)
        }
    }

    public func touchSubAccount(id: String, atMillis: Int64) async throws {
        try await storageDatabase.writer.write { db in
            try AccountLockQueries.touchSubAccount(db, last_used_at: atMillis, id: id)
        }
    }

    public func deleteSubAccount(id: String) async throws {
        try await storageDatabase.writer.write { db in
            if let account = try AccountLockQueries.selectSubAccount(id: id).fetchOne(db) {
                let accountId = Self.subAccountPrefix + id
                try AccountItemQueries.deleteFavoritesOfAccount(
                    db,
                    base_url: account.baseUrl,
                    account_id: accountId,
                )
                try AccountItemQueries.deleteChoicesOfAccount(
                    db,
                    base_url: account.baseUrl,
                    account_id: accountId,
                )
                try AccountItemQueries.deleteProgressOfAccount(
                    db,
                    base_url: account.baseUrl,
                    account_id: accountId,
                )
                try TraktLinkQueries.removeLink(
                    db,
                    base_url: account.baseUrl,
                    account_id: accountId,
                )
            }
            try AccountLockQueries.deleteSubAccount(db, id: id)
        }
    }
}
