// swiftlint:disable line_length - test fixtures and expected output, kept as they are on the wire or the screen
import CoreStorageApi
import Foundation
import GRDB
import XCTest

@testable import CoreStorageImpl

/// What only the database has: its fixed codes, its schema and its file.
final class SqlDatabaseTests: XCTestCase {
    private let den = "http://den.media.example"

    func testServerKindsAreStoredAsFixedCodes() async throws {
        let stores = try TestStores()
        try await stores.servers.saveServer(baseUrl: den, kind: .plex, name: "Den")
        let code = try await stores.database.writer.read { db in
            try Int64.fetchOne(db, sql: "SELECT kind FROM saved_server")
        }
        XCTAssertEqual(code, 1)
        XCTAssertEqual(ServerKindCode.encode(.jellyfin), 0)
        XCTAssertThrowsError(try ServerKindCode.decode(7))
    }

    /// The tables as each .sq file declares them are the ones the migration makes.
    func testTheSqFilesDeclareTheMigratedSchema() throws {
        let declared = try DatabaseQueue()
        let statements =
            SavedServerQueries.schemaStatements + SavedUserQueries.schemaStatements
            + LibraryItemQueries.schemaStatements
            + CommonSenseQueries.schemaStatements + AccountLockQueries.schemaStatements
            + AccountItemQueries.schemaStatements
            + DeviceQueries.schemaStatements + DisplaySettingQueries.schemaStatements
            + EndingReportQueries.schemaStatements
            + TraktLinkQueries.schemaStatements
        try declared.write { db in for statement in statements { try db.execute(sql: statement) } }
        let migrated = try StorageDatabase.inMemory()
        XCTAssertEqual(try declared.read(schema), try migrated.writer.read(schema))
    }

    func testForeignKeysAreOnAndAFileKeepsItsRows() async throws {
        let file = DatabaseFile(
            path: NSTemporaryDirectory() + UUID().uuidString + "/hourglass.sqlite"
        )
        defer {
            try? FileManager.default.removeItem(
                atPath: (file.path as NSString).deletingLastPathComponent
            )
        }
        let database = StorageDatabase(databaseFile: file)
        let foreignKeys = try await database.writer.read { db in
            try Int.fetchOne(db, sql: "PRAGMA foreign_keys")
        }
        XCTAssertEqual(foreignKeys, 1)
        try await SqlServerStore(storageDatabase: database)
            .saveServer(baseUrl: den, kind: .jellyfin, name: "Den")
        let again = try await SqlServerStore(storageDatabase: StorageDatabase(databaseFile: file))
            .servers()
        XCTAssertEqual(again.map(\.name), ["Den"])
    }

    /// Each table and index, without comments and spacing.
    private func schema(_ db: Database) throws -> [String] {
        try String.fetchAll(
            db,
            sql: """
                SELECT m.name || ': ' || c.name || ' ' || c.type || ' ' || c."notnull" || ' ' || c.pk || ' ' || COALESCE(c.dflt_value, '')
                FROM sqlite_master AS m JOIN pragma_table_info(m.name) AS c
                WHERE m.type = 'table' AND m.name NOT LIKE 'grdb_%' AND m.name NOT LIKE 'sqlite_%'
                UNION ALL
                SELECT m.name || ' references ' || f."table" || ' ' || f."from" || ' ' || f.on_delete
                FROM sqlite_master AS m JOIN pragma_foreign_key_list(m.name) AS f WHERE m.type = 'table'
                UNION ALL
                SELECT 'index ' || name || ' ' || tbl_name FROM sqlite_master WHERE type = 'index' AND name NOT LIKE 'sqlite_%'
                ORDER BY 1
                """,
        )
    }
}
