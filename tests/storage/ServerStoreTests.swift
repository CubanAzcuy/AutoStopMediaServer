import CoreStorageApi
import SdkApi
import XCTest

@testable import CoreStorageImpl

/// Ported from ServerStoreTest.kt: the real SQL on an in-memory database.
final class ServerStoreTests: XCTestCase {
    private let den = "http://den.media.example"
    private let office = "http://office.media.example"

    func testServersSaveRenameAndOrderByLastUsed() async throws {
        let stores = try TestStores()
        let store = stores.servers
        var has = try await store.hasServers()
        XCTAssertFalse(has)

        try await store.saveServer(baseUrl: den, kind: .jellyfin, name: "Den")
        stores.clock.nowMillis = 2_000
        try await store.saveServer(baseUrl: office, kind: .plex, name: "Office")
        has = try await store.hasServers()
        XCTAssertTrue(has)
        var order = try await store.servers().map(\.baseUrl)
        XCTAssertEqual(order, [office, den])
        let officeServer = try await store.server(baseUrl: office)
        XCTAssertEqual(officeServer?.kind, .plex)

        stores.clock.nowMillis = 3_000
        try await store.saveServer(baseUrl: den, kind: .jellyfin, name: "Living room")
        let denServer = try await store.server(baseUrl: den)
        XCTAssertEqual(denServer?.name, "Living room")
        XCTAssertEqual(denServer?.addedAtMillis, 1_000)  // kept on update
        order = try await store.servers().map(\.baseUrl)
        XCTAssertEqual(order.first, den)
    }

    func testUsersBelongToTheirServerAndResumeTheLastSession() async throws {
        let stores = try TestStores()
        let store = stores.servers
        var session = try await store.lastSession()
        XCTAssertNil(session)
        try await store.saveServer(baseUrl: den, kind: .jellyfin, name: "Den")
        try await store.saveServer(baseUrl: office, kind: .plex, name: "Office")

        stores.clock.nowMillis = 2_000
        try await store.saveUser(
            baseUrl: den,
            userId: "1",
            userName: "Parent",
            imageUrl: nil,
            accessToken: "token-a",
        )
        stores.clock.nowMillis = 3_000
        // Same id on another server is a different user.
        try await store.saveUser(
            baseUrl: office,
            userId: "1",
            userName: "Kid",
            imageUrl: nil,
            accessToken: "token-b",
        )
        let denUsers = try await store.users(baseUrl: den)
        XCTAssertEqual(denUsers.map(\.userName), ["Parent"])

        session = try await store.lastSession()
        XCTAssertEqual(session?.server.baseUrl, office)
        XCTAssertEqual(session?.server.kind, .plex)
        XCTAssertEqual(session?.server.name, "Office")
        XCTAssertEqual(session?.user.accessToken, "token-b")

        // A new token for the same user replaces the old one.
        stores.clock.nowMillis = 4_000
        try await store.saveUser(
            baseUrl: den,
            userId: "1",
            userName: "Parent",
            imageUrl: nil,
            accessToken: "token-a2",
        )
        session = try await store.lastSession()
        XCTAssertEqual(session?.user.accessToken, "token-a2")
        let servers = try await store.servers()
        XCTAssertEqual(servers.first?.baseUrl, den)  // signing in marks the server used

        try await store.removeUser(baseUrl: den, userId: "1")
        let remaining = try await store.users(baseUrl: den)
        XCTAssertEqual(remaining, [])
    }

    func testTouchingAUserMarksThemAndTheirServerAsUsed() async throws {
        let stores = try TestStores()
        let store = stores.servers
        try await store.saveServer(baseUrl: den, kind: .jellyfin, name: "Den")
        try await store.saveUser(
            baseUrl: den,
            userId: "1",
            userName: "One",
            imageUrl: nil,
            accessToken: "a",
        )
        stores.clock.nowMillis = 2_000
        try await store.saveUser(
            baseUrl: den,
            userId: "2",
            userName: "Two",
            imageUrl: nil,
            accessToken: "b",
        )
        stores.clock.nowMillis = 3_000
        try await store.touchUser(baseUrl: den, userId: "1")
        let users = try await store.users(baseUrl: den)
        XCTAssertEqual(users.map(\.userId), ["1", "2"])
        let server = try await store.server(baseUrl: den)
        XCTAssertEqual(server?.lastUsedAtMillis, 3_000)
    }

    func testRemovingAServerRemovesItsUsers() async throws {
        let store = try TestStores().servers
        try await store.saveServer(baseUrl: den, kind: .jellyfin, name: "Den")
        try await store.saveUser(
            baseUrl: den,
            userId: "1",
            userName: "Parent",
            imageUrl: nil,
            accessToken: "token",
        )

        try await store.removeServer(baseUrl: den)

        let server = try await store.server(baseUrl: den)
        let users = try await store.users(baseUrl: den)
        let session = try await store.lastSession()
        XCTAssertNil(server)
        XCTAssertEqual(users, [])
        XCTAssertNil(session)
    }

    func testAUserNeedsASavedServer() async throws {
        let store = try TestStores().servers
        do {
            try await store.saveUser(
                baseUrl: "http://nowhere.media.example",
                userId: "1",
                userName: "Parent",
                imageUrl: nil,
                accessToken: "token",
            )
            XCTFail("It was saved.")
        } catch {}
    }

    /// The cascade trap: a user (or server) saved again must be updated in place, or their library
    /// goes.
    func testSigningInAgainKeepsTheSavedLibrary() async throws {
        let stores = try TestStores()
        let owner = LibraryOwner(baseUrl: den, userId: "1")
        try await stores.servers.saveServer(baseUrl: den, kind: .jellyfin, name: "Den")
        try await stores.servers.saveUser(
            baseUrl: den,
            userId: "1",
            userName: "Parent",
            imageUrl: nil,
            accessToken: "token",
        )
        try await stores.catalog.saveLibrary(owner: owner, kind: .movie, items: [film()])

        stores.clock.nowMillis = 2_000
        try await stores.servers.saveUser(
            baseUrl: den,
            userId: "1",
            userName: "Renamed",
            imageUrl: "\(den)/a.png",
            accessToken: "token-2",
        )
        try await stores.servers.saveUser(
            baseUrl: den,
            userId: "1",
            userName: "Renamed",
            imageUrl: "\(den)/a.png",
            accessToken: "token-2",
        )
        try await stores.servers.saveServer(baseUrl: den, kind: .jellyfin, name: "Living room")

        let items = try await stores.catalog.items(owner: owner, itemIds: ["m1"])
        XCTAssertEqual(items, [film()])
        let users = try await stores.servers.users(baseUrl: den)
        XCTAssertEqual(
            users,
            [
                SavedUser(
                    baseUrl: den,
                    userId: "1",
                    userName: "Renamed",
                    imageUrl: "\(den)/a.png",
                    accessToken: "token-2",
                    lastUsedAtMillis: 2_000,
                )
            ],
        )
    }

    func testRemovingAUserRemovesTheirLibraryOnly() async throws {
        let stores = try TestStores()
        let owner = LibraryOwner(baseUrl: den, userId: "1")
        try await stores.servers.saveServer(baseUrl: den, kind: .jellyfin, name: "Den")
        try await stores.servers.saveUser(
            baseUrl: den,
            userId: "1",
            userName: "Parent",
            imageUrl: nil,
            accessToken: "token",
        )
        try await stores.catalog.saveLibrary(owner: owner, kind: .movie, items: [film()])
        try await stores.servers.removeUser(baseUrl: den, userId: "1")
        let items = try await stores.catalog.items(owner: owner, itemIds: ["m1"])
        XCTAssertEqual(items, [])
    }

    func testSavingAReviewAgainKeepsTheOtherTitlesLinkedToIt() async throws {
        let catalog = try TestStores().catalog
        try await catalog.saveCommonSense(baseUrl: den, found: ["m1": review()], notFound: [])
        try await catalog.saveCommonSense(
            baseUrl: office,
            found: ["9": review(ageRecommendation: 9)],
            notFound: [],
        )

        let saved = await first(catalog.observeCommonSense(baseUrl: den, itemId: "m1"))
        XCTAssertEqual(saved??.ageRecommendation, 9)
    }

    func testRemovingAServerLeavesNothingSavedForIt() async throws {
        let stores = try TestStores()
        let account = AccountKey(baseUrl: den, accountId: "1")
        try await stores.servers.saveServer(baseUrl: den, kind: .jellyfin, name: "Den")
        try await stores.servers.saveUser(
            baseUrl: den,
            userId: "1",
            userName: "Parent",
            imageUrl: nil,
            accessToken: "token",
        )
        try await stores.traktLinks.save(
            account: account,
            link: StoredTraktLink(
                username: "watcher",
                accessToken: "access",
                refreshToken: "refresh",
                expiresAtMillis: 5_000,
            ),
        )
        try await stores.catalog.setOwnAge(baseUrl: den, itemId: "m1", age: 12)
        try await stores.catalog.saveCommonSense(
            baseUrl: den,
            found: ["m1": review()],
            notFound: [],
        )
        try await stores.catalog.saveCandidates(
            baseUrl: den,
            candidates: ["m2": ["https://media.example/review"]],
        )
        try await stores.reports.save(
            StoredEndingReport(
                baseUrl: den,
                accountId: "1",
                accountName: "Parent",
                itemId: "m1",
                title: "Film",
                filePath: nil,
                positionMs: 1,
                runtimeMs: nil,
                reportedAtMillis: 1,
            )
        )

        try await stores.items.setFavorite(account: account, itemId: "m1", favorite: true)
        try await stores.items.saveProgress(
            account: account,
            itemId: "m1",
            positionMs: 1,
            played: false,
        )

        try await stores.servers.removeServer(baseUrl: den)

        let favorites = try await stores.items.favorites(account: account)
        let progress = try await stores.items.progress(account: account)
        XCTAssertEqual(favorites, [])
        XCTAssertTrue(progress.isEmpty)
        let link = await first(stores.traktLinks.link(account: account))
        let age = await first(stores.catalog.observeOwnAge(baseUrl: den, itemId: "m1"))
        let saved = await first(stores.catalog.observeCommonSense(baseUrl: den, itemId: "m1"))
        let candidates = try await stores.catalog.candidates(baseUrl: den)
        let unsent = try await stores.reports.unsent()
        XCTAssertEqual(link, .some(nil))
        XCTAssertEqual(age, .some(nil))
        XCTAssertEqual(saved, .some(nil))
        XCTAssertTrue(candidates.isEmpty)
        XCTAssertTrue(unsent.isEmpty)
    }

    func testObserveServersEmitsOnChange() async throws {
        let store = try TestStores().servers
        var iterator = store.observeServers().makeAsyncIterator()
        let empty = await iterator.next()
        XCTAssertEqual(empty, [])
        try await store.saveServer(baseUrl: den, kind: .jellyfin, name: "Den")
        let one = await iterator.next()
        XCTAssertEqual(one?.map(\.name), ["Den"])
    }

    func testObserveUsersEmitsOnChange() async throws {
        let store = try TestStores().servers
        try await store.saveServer(baseUrl: den, kind: .jellyfin, name: "Den")
        var iterator = store.observeUsers(baseUrl: den).makeAsyncIterator()
        let empty = await iterator.next()
        XCTAssertEqual(empty, [])
        try await store.saveUser(
            baseUrl: den,
            userId: "1",
            userName: "Parent",
            imageUrl: nil,
            accessToken: "token",
        )
        let one = await iterator.next()
        XCTAssertEqual(one?.map(\.userName), ["Parent"])
    }
}
