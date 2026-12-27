import CoreStorageApi
@testable import CoreStorageImpl
import Foundation
import GRDB
import SdkApi
import XCTest

/// What the Kotlin tests don't cover: every other store's round trip, the schema and the file.
final class StoreRoundTripTests: XCTestCase {
    private let den = "http://den.media.example"

    func testProgressKeepsTheWatchCountAndListsWhatIsStartedAndRewatched() async throws {
        let stores = try TestStores()
        let items = stores.items
        let account = AccountKey(baseUrl: den, accountId: "sub:sub-1")
        try await items.saveProgress(account: account, itemId: "m1", positionMs: 500, played: false)
        try await items.addWatch(account: account, itemId: "m1")
        stores.clock.nowMillis = 2_000
        try await items.saveProgress(account: account, itemId: "m2", positionMs: 700, played: false)
        try await items.saveProgress(account: account, itemId: "m3", positionMs: 0, played: true)
        var started = try await items.inProgress(account: account, limit: 10)
        XCTAssertEqual(started.map(\.itemId), ["m2", "m1"])
        started = try await items.inProgress(account: account, limit: 1)
        XCTAssertEqual(started.map(\.itemId), ["m2"])

        stores.clock.nowMillis = 3_000
        try await items.saveProgress(account: account, itemId: "m1", positionMs: 0, played: true)
        try await items.addWatch(account: account, itemId: "m1")
        let progress = try await items.progress(account: account)
        XCTAssertEqual(progress["m1"], StoredProgress(itemId: "m1", positionMs: 0, played: true, updatedAtMillis: 3_000, watches: 2))
        XCTAssertEqual(progress.count, 3)
        let rewatched = try await items.rewatched(account: account, limit: 10)
        XCTAssertEqual(rewatched, ["m1"])
    }

    func testFavoritesAreNewestFirst() async throws {
        let stores = try TestStores()
        let account = AccountKey(baseUrl: den, accountId: "1")
        try await stores.items.setFavorite(account: account, itemId: "a", favorite: true)
        stores.clock.nowMillis = 2_000
        try await stores.items.setFavorite(account: account, itemId: "b", favorite: true)
        let favorites = try await stores.items.favorites(account: account)
        XCTAssertEqual(favorites, ["b", "a"])
    }

    func testTheLibraryKeepsWhatTheLastLoadSawAndItsFacts() async throws {
        let stores = try TestStores()
        let catalog = stores.catalog
        let owner = LibraryOwner(baseUrl: den, userId: "1")
        try await stores.servers.saveServer(baseUrl: den, kind: .jellyfin, name: "Den")
        try await stores.servers.saveUser(baseUrl: den, userId: "1", userName: "Parent", imageUrl: nil, accessToken: "token")
        let full = CatalogItem(itemId: "m1", kind: .movie, title: "Alpha", sortName: "alpha", year: nil, overview: "About it.",
                               genres: ["Drama", "Family"], officialRating: nil, posterUrl: "\(den)/p.jpg", runtimeMs: 90)
        try await catalog.saveLibrary(owner: owner, kind: .movie, items: [full, film("m2", title: "Beta")])
        try await catalog.saveLibrary(owner: owner, kind: .show, items: [film("s1", title: "Gamma", kind: .show)])
        stores.clock.nowMillis = 2_000
        try await catalog.saveLibrary(owner: owner, kind: .movie, items: [full])
        var found = try await catalog.items(owner: owner, itemIds: ["m1", "m2", "s1"])
        XCTAssertEqual(found, [full, film("s1", title: "Gamma", kind: .show)])
        let runtimes = try await catalog.runtimes(owner: owner)
        XCTAssertEqual(runtimes, ["m1": 90])
        found = try await catalog.notLookedUp(owner: owner)
        XCTAssertEqual(found.map(\.itemId), ["m1", "s1"])

        let areas = [ContentAreaLevel(area: .positiveMessages, level: 3), ContentAreaLevel(area: .violence, level: 0)]
        try await catalog.saveCommonSense(baseUrl: den, found: ["m1": review(contentAreas: areas)], notFound: ["s1"])
        try await catalog.setOwnAge(baseUrl: den, itemId: "s1", age: 6)
        found = try await catalog.notLookedUp(owner: owner)
        XCTAssertEqual(found, [])
        let facts = try await catalog.ageFacts(owner: owner)
        XCTAssertEqual(facts, ["m1": AgeFacts(officialRating: nil, commonSenseAge: 8),
                               "s1": AgeFacts(officialRating: "PG", commonSenseAge: nil, ownAge: 6)])
        let saved = await first(catalog.observeCommonSense(baseUrl: den, itemId: "m1"))
        XCTAssertEqual(saved??.contentAreas, areas)
        let ratings = await first(catalog.observeRatings(owner: owner))
        XCTAssertEqual(ratings, [
            CatalogRating(item: full, lookedUp: true, reviewUrl: "https://media.example/film", commonSenseAge: 8),
            CatalogRating(item: film("s1", title: "Gamma", kind: .show), lookedUp: true, reviewUrl: nil, commonSenseAge: nil, ownAge: 6),
        ])
    }

    func testOwnAgeIsObservedAndCleared() async throws {
        let catalog = try TestStores().catalog
        var iterator = catalog.observeOwnAge(baseUrl: den, itemId: "m1").makeAsyncIterator()
        var age = await iterator.next()
        XCTAssertEqual(age, .some(nil))
        try await catalog.setOwnAge(baseUrl: den, itemId: "m1", age: 10)
        age = await iterator.next()
        XCTAssertEqual(age, .some(10))
        try await catalog.setOwnAge(baseUrl: den, itemId: "m1", age: nil)
        age = await iterator.next()
        XCTAssertEqual(age, .some(nil))
    }

    func testCandidatesAreReplacedAndCleared() async throws {
        let catalog = try TestStores().catalog
        try await catalog.saveCandidates(baseUrl: den, candidates: ["m1": ["https://media.example/a", "https://media.example/b"]])
        try await catalog.saveCandidates(baseUrl: den, candidates: ["m2": ["https://media.example/c"]])
        var candidates = try await catalog.candidates(baseUrl: den)
        XCTAssertEqual(candidates, ["m2": ["https://media.example/c"]])
        try await catalog.clearCandidates(baseUrl: den)
        candidates = try await catalog.candidates(baseUrl: den)
        XCTAssertEqual(candidates, [:])
    }

    func testEndingReportsAreUnsentUntilMarked() async throws {
        let reports = try TestStores().reports
        let later = StoredEndingReport(baseUrl: den, accountId: "1", accountName: "Parent", itemId: "e2", title: "Two", filePath: "/shows/two",
                                       positionMs: 5, runtimeMs: 9, reportedAtMillis: 20)
        let earlier = StoredEndingReport(baseUrl: den, accountId: "1", accountName: "Parent", itemId: "e1", title: "One", filePath: nil,
                                         positionMs: 4, runtimeMs: nil, reportedAtMillis: 10)
        try await reports.save(later)
        try await reports.save(earlier)
        var unsent = try await reports.unsent()
        XCTAssertEqual(unsent.map(\.itemId), ["e1", "e2"])
        var expected = later
        expected.id = unsent[1].id
        XCTAssertEqual(unsent[1], expected)
        try await reports.markSent(id: unsent[0].id, atMillis: 30)
        unsent = try await reports.unsent()
        XCTAssertEqual(unsent.map(\.itemId), ["e2"])
    }

    func testTheFirstDeviceIdStays() throws {
        let devices = try TestStores().devices
        XCTAssertNil(try devices.deviceId())
        try devices.saveDeviceId("first")
        try devices.saveDeviceId("second")
        XCTAssertEqual(try devices.deviceId(), "first")
    }

    func testTheLoadingStyleIsObserved() async throws {
        let display = try TestStores().display
        var iterator = display.loadingStyle.makeAsyncIterator()
        var style = await iterator.next()
        XCTAssertEqual(style, .some(nil))
        try await display.setLoadingStyle("flip")
        style = await iterator.next()
        XCTAssertEqual(style, .some("flip"))
        try await display.setLoadingStyle("led")
        style = await iterator.next()
        XCTAssertEqual(style, .some("led"))
    }

    func testATraktLinkIsSavedObservedAndRemoved() async throws {
        let links = try TestStores().traktLinks
        let account = AccountKey(baseUrl: den, accountId: "1")
        let link = StoredTraktLink(username: "watcher", accessToken: "access", refreshToken: "refresh", expiresAtMillis: 5_000)
        var iterator = links.link(account: account).makeAsyncIterator()
        var saved = await iterator.next()
        XCTAssertEqual(saved, .some(nil))
        try await links.save(account: account, link: link)
        saved = await iterator.next()
        XCTAssertEqual(saved, .some(link))
        try await links.remove(account: account)
        saved = await iterator.next()
        XCTAssertEqual(saved, .some(nil))
    }

    func testServerKindsAreStoredAsFixedCodes() async throws {
        let stores = try TestStores()
        try await stores.servers.saveServer(baseUrl: den, kind: .plex, name: "Den")
        let code = try await stores.database.writer.read { db in try Int64.fetchOne(db, sql: "SELECT kind FROM saved_server") }
        XCTAssertEqual(code, 1)
        XCTAssertEqual(ServerKindCode.encode(.jellyfin), 0)
        XCTAssertThrowsError(try ServerKindCode.decode(7))
    }

    /// The tables as each .sq file declares them are the ones the migration makes.
    func testTheSqFilesDeclareTheMigratedSchema() throws {
        let declared = try DatabaseQueue()
        let statements = SavedServerQueries.schemaStatements + SavedUserQueries.schemaStatements + LibraryItemQueries.schemaStatements
            + CommonSenseQueries.schemaStatements + AccountLockQueries.schemaStatements + AccountItemQueries.schemaStatements
            + DeviceQueries.schemaStatements + DisplaySettingQueries.schemaStatements + EndingReportQueries.schemaStatements
            + TraktLinkQueries.schemaStatements
        try declared.write { db in for statement in statements { try db.execute(sql: statement) } }
        let migrated = try StorageDatabase.inMemory()
        XCTAssertEqual(try declared.read(schema), try migrated.writer.read(schema))
    }

    func testForeignKeysAreOnAndAFileKeepsItsRows() async throws {
        let file = DatabaseFile(path: NSTemporaryDirectory() + UUID().uuidString + "/hourglass.sqlite")
        defer { try? FileManager.default.removeItem(atPath: (file.path as NSString).deletingLastPathComponent) }
        let database = StorageDatabase(databaseFile: file)
        let foreignKeys = try await database.writer.read { db in try Int.fetchOne(db, sql: "PRAGMA foreign_keys") }
        XCTAssertEqual(foreignKeys, 1)
        try await SqlServerStore(storageDatabase: database).saveServer(baseUrl: den, kind: .jellyfin, name: "Den")
        let again = try await SqlServerStore(storageDatabase: StorageDatabase(databaseFile: file)).servers()
        XCTAssertEqual(again.map(\.name), ["Den"])
    }

    /// Each table and index, without comments and spacing.
    private func schema(_ db: Database) throws -> [String] {
        try String.fetchAll(db, sql: """
            SELECT m.name || ': ' || c.name || ' ' || c.type || ' ' || c."notnull" || ' ' || c.pk || ' ' || COALESCE(c.dflt_value, '')
            FROM sqlite_master AS m JOIN pragma_table_info(m.name) AS c
            WHERE m.type = 'table' AND m.name NOT LIKE 'grdb_%' AND m.name NOT LIKE 'sqlite_%'
            UNION ALL
            SELECT m.name || ' references ' || f."table" || ' ' || f."from" || ' ' || f.on_delete
            FROM sqlite_master AS m JOIN pragma_foreign_key_list(m.name) AS f WHERE m.type = 'table'
            UNION ALL
            SELECT 'index ' || name || ' ' || tbl_name FROM sqlite_master WHERE type = 'index' AND name NOT LIKE 'sqlite_%'
            ORDER BY 1
            """)
    }
}
