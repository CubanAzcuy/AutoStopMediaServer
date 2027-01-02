import CoreStorageApi
import Foundation
import GRDB
import GRDBSq
import SafeDI
import SdkApi

// Secrets: access tokens, Trakt tokens and PIN hashes are kept in this database, as the Kotlin app
// keeps them. SwiftMultiplatformStorage's secret store would be the better place for the tokens
// later.

/// Where the database is. The app says: its own extension of this makes it (`standard()` is the
/// usual answer).
public struct DatabaseFile: Sendable {
    public static let appName = "gives.robert.hourglass"
    public static let fileName = "hourglass.sqlite"

    public var path: String

    public init(path: String) {
        self.path = path
    }

    /// In the platform's folder for databases.
    public static func standard() throws -> DatabaseFile {
        DatabaseFile(
            path: try PlatformStoragePaths.databaseURL(appName: appName, fileName: fileName).path
        )
    }
}

/// The database: one SQLite file and one connection pool for the whole process, with foreign keys
/// on. Ask for a store (e.g. `ServerStore`) rather than the database itself.
@Instantiable
public final class StorageDatabase: Instantiable, Sendable {
    @Instantiated let databaseFile: DatabaseFile
    let writer: any DatabaseWriter

    /// Creates the file on first use and runs the .sqm migrations it hasn't had.
    public init(databaseFile: DatabaseFile) {
        self.databaseFile = databaseFile
        do {
            let pool = try makeDatabasePool(at: databaseFile.path)
            try Self.migrate(pool)
            writer = pool
        } catch { fatalError("No place to keep the servers and accounts: \(error)") }
    }

    private init(inMemory writer: any DatabaseWriter) {
        databaseFile = DatabaseFile(path: ":memory:")
        self.writer = writer
    }

    /// An empty database that is gone with this object, for tests.
    public static func inMemory() throws -> StorageDatabase {
        let queue = try makeInMemoryDatabaseQueue()
        try migrate(queue)
        return StorageDatabase(inMemory: queue)
    }

    private static func migrate(_ writer: any DatabaseWriter) throws {
        try MigrationRunner.makeMigrator(migrations: GeneratedMigrations.all).migrate(writer)
    }
}

/// Stores `ServerKind` as a fixed number. Not the case's place in the enum: reordering or adding
/// kinds must never change what's already saved. Give a new kind the next unused code.
enum ServerKindCode {
    static func decode(_ databaseValue: Int64) throws -> ServerKind {
        switch databaseValue {
            case 0: return .jellyfin
            case 1: return .plex
            default: throw UnknownServerKind(code: databaseValue)
        }
    }

    static func encode(_ kind: ServerKind) -> Int64 {
        switch kind {
            case .jellyfin: return 0
            case .plex: return 1
        }
    }
}

struct UnknownServerKind: Error, Equatable {
    let code: Int64
}

/// The time a row is saved at, in epoch milliseconds.
@Sendable
public func currentTimeMillis() -> Int64 {
    Int64(Date().timeIntervalSince1970 * 1000)
}
