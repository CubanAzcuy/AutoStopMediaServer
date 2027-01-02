import CoreStorageApi
import SafeDI
import SdkApi
import SwiftMultiplatformKeyValue

/// `ServerStore` in the browser. A sign-in's access token is in `localStorage` as it is: see
/// `StorageDatabase`.
@Instantiable(fulfillingAdditionalTypes: [ServerStore.self])
public final class WebServerStore: ServerStore, Instantiable {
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
        let database = storageDatabase
        return database.observedValues { await Self.servers(database) }
    }

    public func servers() async throws -> [SavedServer] {
        await Self.servers(storageDatabase)
    }

    public func server(baseUrl: String) async throws -> SavedServer? {
        await Self.servers(storageDatabase).first { $0.baseUrl == baseUrl }
    }

    public func hasServers() async throws -> Bool {
        await !Self.servers(storageDatabase).isEmpty
    }

    public func saveServer(baseUrl: String, kind: ServerKind, name: String) async throws {
        let time = now()
        try await storageDatabase.changeRecord(SharedRecord.servers.key, empty: [SavedServer]()) {
            servers in
            if let place = servers.firstIndex(where: { $0.baseUrl == baseUrl }) {
                servers[place].kind = kind
                servers[place].name = name
                servers[place].lastUsedAtMillis = time
            } else {
                servers.append(
                    SavedServer(
                        baseUrl: baseUrl,
                        kind: kind,
                        name: name,
                        addedAtMillis: time,
                        lastUsedAtMillis: time,
                    )
                )
            }
        }
    }

    /// As the database's: the server and everything saved under its address; only the reviews,
    /// which servers share, stay. In one write.
    public func removeServer(baseUrl: String) async throws {
        let under = joined(baseUrl, "")
        var changes = [
            StorageDatabase.edit(SharedRecord.users.key, empty: [SavedUser]()) { users in
                users.removeAll { $0.baseUrl == baseUrl }
            },
            StorageDatabase.edit(SharedRecord.servers.key, empty: [SavedServer]()) { servers in
                servers.removeAll { $0.baseUrl == baseUrl }
            },
            StorageDatabase.edit(SharedRecord.traktLinks.key, empty: [String: StoredTraktLink]()) {
                links in
                links = links.filter { !$0.key.utf8.starts(with: under.utf8) }
            },
            StorageDatabase.edit(SharedRecord.subAccounts.key, empty: [StoredSubAccount]()) {
                accounts in
                accounts.removeAll { $0.baseUrl == baseUrl }
            },
            StorageDatabase.edit(SharedRecord.pins.key, empty: [String: StoredPin]()) { pins in
                pins = pins.filter { !$0.key.utf8.starts(with: under.utf8) }
            },
            StorageDatabase.edit(SharedRecord.reports.key, empty: SavedReports()) { reports in
                reports.rows.removeAll { $0.report.baseUrl == baseUrl }
            },
        ]
        for table in [
            "library", "favorites", "choices", "progress", "ownAges", "links", "candidates",
        ] {
            changes.append(StorageDatabase.removal([table, baseUrl]))
        }
        try await storageDatabase.write(changes)
    }

    public func observeUsers(baseUrl: String) -> AsyncStream<[SavedUser]> {
        let database = storageDatabase
        return database.observedValues { await Self.users(database, baseUrl: baseUrl) }
    }

    public func users(baseUrl: String) async throws -> [SavedUser] {
        await Self.users(storageDatabase, baseUrl: baseUrl)
    }

    public func saveUser(
        baseUrl: String,
        userId: String,
        userName: String,
        imageUrl: String?,
        accessToken: String,
    ) async throws {
        let time = now()
        guard try await server(baseUrl: baseUrl) != nil else { throw UnsavedServer() }
        let user = SavedUser(
            baseUrl: baseUrl,
            userId: userId,
            userName: userName,
            imageUrl: imageUrl,
            accessToken: accessToken,
            lastUsedAtMillis: time,
        )
        try await storageDatabase.write([
            StorageDatabase.edit(SharedRecord.users.key, empty: [SavedUser]()) { users in
                users.removeAll { $0.baseUrl == baseUrl && $0.userId == userId }
                users.append(user)
            },
            Self.touching(baseUrl, at: time),
        ])
    }

    public func touchUser(baseUrl: String, userId: String) async throws {
        let time = now()
        try await storageDatabase.write([
            StorageDatabase.edit(SharedRecord.users.key, empty: [SavedUser]()) { users in
                guard
                    let place = users.firstIndex(where: {
                        $0.baseUrl == baseUrl && $0.userId == userId
                    })
                else { return }
                users[place].lastUsedAtMillis = time
            },
            Self.touching(baseUrl, at: time),
        ])
    }

    public func removeUser(baseUrl: String, userId: String) async throws {
        try await storageDatabase.write([
            StorageDatabase.edit(SharedRecord.users.key, empty: [SavedUser]()) { users in
                users.removeAll { $0.baseUrl == baseUrl && $0.userId == userId }
            },
            StorageDatabase.removal(["library", baseUrl, userId]),
        ])
    }

    public func lastSession() async throws -> SavedSession? {
        let users: [SavedUser] = await storageDatabase.value(.users) ?? []
        let servers = await Self.servers(storageDatabase)
        let signedIn = users.compactMap { user in
            servers.first { $0.baseUrl == user.baseUrl }
                .map { server in
                    // When it was added isn't needed to resume.
                    SavedSession(
                        server: SavedServer(
                            baseUrl: server.baseUrl,
                            kind: server.kind,
                            name: server.name,
                            addedAtMillis: 0,
                            lastUsedAtMillis: user.lastUsedAtMillis,
                        ),
                        user: user,
                    )
                }
        }
        return signedIn.max { $0.user.lastUsedAtMillis < $1.user.lastUsedAtMillis }
    }

    private static func touching(_ baseUrl: String, at time: Int64) -> RecordChange {
        StorageDatabase.edit(SharedRecord.servers.key, empty: [SavedServer]()) { servers in
            guard let place = servers.firstIndex(where: { $0.baseUrl == baseUrl }) else { return }
            servers[place].lastUsedAtMillis = time
        }
    }

    private static func servers(_ database: StorageDatabase) async -> [SavedServer] {
        (await database.value(.servers, as: [SavedServer].self) ?? [])
            .sorted { $0.lastUsedAtMillis > $1.lastUsedAtMillis }
    }

    private static func users(_ database: StorageDatabase, baseUrl: String) async -> [SavedUser] {
        (await database.value(.users, as: [SavedUser].self) ?? []).filter { $0.baseUrl == baseUrl }
            .sorted { $0.lastUsedAtMillis > $1.lastUsedAtMillis }
    }
}

/// A user was saved for a server that isn't.
struct UnsavedServer: Error, Equatable {}
