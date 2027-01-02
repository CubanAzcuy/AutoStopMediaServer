import CoreStorageApi
import GRDB
import GRDBSq
import SafeDI
import SdkApi

/// `ServerStore` on the app's SQLite database (SavedServer.sq, SavedUser.sq).
@Instantiable(fulfillingAdditionalTypes: [ServerStore.self])
public final class SqlServerStore: ServerStore, Instantiable {
    @Received let storageDatabase: StorageDatabase
    private let now: @Sendable () -> Int64

    public init(
        storageDatabase: StorageDatabase,
        now: @escaping @Sendable () -> Int64 = currentTimeMillis,
    ) {
        self.storageDatabase = storageDatabase
        self.now = now
    }

    public func observeServers() -> AsyncStream<[SavedServer]> {
        storageDatabase.observedValues(Self.allServers)
    }

    public func servers() async throws -> [SavedServer] {
        try await storageDatabase.writer.read(Self.allServers)
    }

    public func server(baseUrl: String) async throws -> SavedServer? {
        try await storageDatabase.writer.read { db in
            try SavedServerQueries.selectByUrl(base_url: baseUrl).fetchOne(db)
                .map { row in
                    SavedServer(
                        baseUrl: row.baseUrl,
                        kind: try ServerKindCode.decode(row.kind),
                        name: row.name,
                        addedAtMillis: row.addedAt,
                        lastUsedAtMillis: row.lastUsedAt,
                    )
                }
        }
    }

    public func hasServers() async throws -> Bool {
        try await storageDatabase.writer.read { db in
            try (SavedServerQueries.count().fetchOne(db)?.count ?? 0) > 0
        }
    }

    public func saveServer(baseUrl: String, kind: ServerKind, name: String) async throws {
        let time = now()
        try await storageDatabase.writer.write { db in
            try SavedServerQueries.upsert(
                db,
                base_url: baseUrl,
                kind: ServerKindCode.encode(kind),
                name: name,
                added_at: time,
                last_used_at: time,
            )
        }
    }

    /// Removes the server and everything saved under its address: its users and their libraries
    /// (cascade), their PINs and sub accounts, every account's favourites, picks, progress and
    /// Trakt link, the hand-set ages, Common Sense links and candidates, and ending reports. (The
    /// reviews themselves are shared between servers and stay.) Removing one user keeps all but
    /// their library: a rejected token removes the user, and signing in again should find the rest.
    public func removeServer(baseUrl: String) async throws {
        try await storageDatabase.writer.write { db in
            try SavedServerQueries.delete(db, base_url: baseUrl)
            try AccountLockQueries.deleteSubAccountsOnServer(db, base_url: baseUrl)
            try AccountLockQueries.deletePinsOnServer(db, base_url: baseUrl)
            try AccountItemQueries.deleteFavoritesOnServer(db, base_url: baseUrl)
            try AccountItemQueries.deleteChoicesOnServer(db, base_url: baseUrl)
            try AccountItemQueries.deleteProgressOnServer(db, base_url: baseUrl)
            try TraktLinkQueries.deleteLinksOnServer(db, base_url: baseUrl)
            try LibraryItemQueries.deleteOwnAgesOnServer(db, base_url: baseUrl)
            try CommonSenseQueries.deleteTitleLinksOnServer(db, base_url: baseUrl)
            try CommonSenseQueries.clearCandidates(db, base_url: baseUrl)
            try EndingReportQueries.deleteReportsOnServer(db, base_url: baseUrl)
        }
    }

    public func observeUsers(baseUrl: String) -> AsyncStream<[SavedUser]> {
        storageDatabase.observedValues { db in try Self.users(db, baseUrl: baseUrl) }
    }

    public func users(baseUrl: String) async throws -> [SavedUser] {
        try await storageDatabase.writer.read { db in try Self.users(db, baseUrl: baseUrl) }
    }

    public func saveUser(
        baseUrl: String,
        userId: String,
        userName: String,
        imageUrl: String?,
        accessToken: String,
    ) async throws {
        let time = now()
        try await storageDatabase.writer.write { db in
            try SavedUserQueries.upsert(
                db,
                base_url: baseUrl,
                user_id: userId,
                user_name: userName,
                user_image_url: imageUrl,
                access_token: accessToken,
                last_used_at: time,
            )
            try SavedServerQueries.touch(db, last_used_at: time, base_url: baseUrl)
        }
    }

    public func touchUser(baseUrl: String, userId: String) async throws {
        let time = now()
        try await storageDatabase.writer.write { db in
            try SavedUserQueries.touch(db, last_used_at: time, base_url: baseUrl, user_id: userId)
            try SavedServerQueries.touch(db, last_used_at: time, base_url: baseUrl)
        }
    }

    public func removeUser(baseUrl: String, userId: String) async throws {
        try await storageDatabase.writer.write { db in
            try SavedUserQueries.delete(db, base_url: baseUrl, user_id: userId)
        }
    }

    public func lastSession() async throws -> SavedSession? {
        try await storageDatabase.writer.read { db in
            try SavedUserQueries.selectLastSession().fetchOne(db)
                .map { row in
                    SavedSession(
                        server: SavedServer(
                            baseUrl: row.baseUrl,
                            kind: try ServerKindCode.decode(row.kind),
                            name: row.name,
                            addedAtMillis: 0,  // not selected; not needed to resume
                            lastUsedAtMillis: row.lastUsedAt,
                        ),
                        user: SavedUser(
                            baseUrl: row.baseUrl,
                            userId: row.userId,
                            userName: row.userName,
                            imageUrl: row.userImageUrl,
                            accessToken: row.accessToken,
                            lastUsedAtMillis: row.lastUsedAt,
                        ),
                    )
                }
        }
    }

    @Sendable
    private static func allServers(_ db: Database) throws -> [SavedServer] {
        try SavedServerQueries.selectAll().fetchAll(db)
            .map { row in
                SavedServer(
                    baseUrl: row.baseUrl,
                    kind: try ServerKindCode.decode(row.kind),
                    name: row.name,
                    addedAtMillis: row.addedAt,
                    lastUsedAtMillis: row.lastUsedAt,
                )
            }
    }

    private static func users(_ db: Database, baseUrl: String) throws -> [SavedUser] {
        try SavedUserQueries.selectForServer(base_url: baseUrl).fetchAll(db)
            .map { row in
                SavedUser(
                    baseUrl: row.baseUrl,
                    userId: row.userId,
                    userName: row.userName,
                    imageUrl: row.userImageUrl,
                    accessToken: row.accessToken,
                    lastUsedAtMillis: row.lastUsedAt,
                )
            }
    }
}
