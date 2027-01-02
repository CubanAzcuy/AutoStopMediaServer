import CoreStorageApi
import SdkApi
import XCTest

@testable import CoreStorageImpl

/// Ported from AccountLockStoreTest.kt.
final class AccountLockStoreTests: XCTestCase {
    private let den = "http://den.media.example"
    private let child = StoredSubAccount(
        id: "sub-1",
        baseUrl: "http://den.media.example",
        parentUserId: "u1",
        name: "Child",
        maxAge: nil,
        pin: StoredPin(hash: "aa", salt: "bb"),
        createdAtMillis: 1,
        lastUsedAtMillis: 1,
    )

    func testPinsAndSubAccountsRoundTrip() async throws {
        let locks = try TestStores().locks
        try await locks.savePin(
            baseUrl: den,
            userId: "u1",
            pin: StoredPin(hash: "hash", salt: "salt"),
        )
        let pin = try await locks.pin(baseUrl: den, userId: "u1")
        XCTAssertEqual(pin, StoredPin(hash: "hash", salt: "salt"))

        try await locks.insertSubAccount(child)
        var saved = try await locks.subAccount(id: "sub-1")
        XCTAssertEqual(saved, child)
        try await locks.setMaxAge(id: "sub-1", maxAge: 8)
        let all = try await locks.subAccounts(baseUrl: den, parentUserId: "u1")
        XCTAssertEqual(all.map(\.maxAge), [8])
        try await locks.setMaxAge(id: "sub-1", maxAge: nil)
        try await locks.setLook(id: "sub-1", look: "grid")
        try await locks.setTimed(id: "sub-1", timed: true)
        try await locks.touchSubAccount(id: "sub-1", atMillis: 9)
        saved = try await locks.subAccount(id: "sub-1")
        XCTAssertNil(saved?.maxAge, "all ages")
        XCTAssertEqual(saved?.look, "grid")
        XCTAssertEqual(saved?.timed, true)
        XCTAssertEqual(saved?.lastUsedAtMillis, 9)
    }

    func testSubAccountsAreOldestFirst() async throws {
        let locks = try TestStores().locks
        var older = child
        older.id = "sub-0"
        older.createdAtMillis = 0
        try await locks.insertSubAccount(child)
        try await locks.insertSubAccount(older)
        let all = try await locks.subAccounts(baseUrl: den, parentUserId: "u1")
        XCTAssertEqual(all.map(\.id), ["sub-0", "sub-1"])
    }

    func testSigningInAgainKeepsThemAndRemovingTheServerDropsThem() async throws {
        let stores = try TestStores()
        try await stores.servers.saveServer(baseUrl: den, kind: .jellyfin, name: "Den")
        try await stores.servers.saveUser(
            baseUrl: den,
            userId: "u1",
            userName: "Parent",
            imageUrl: nil,
            accessToken: "token-1",
        )
        try await stores.locks.savePin(
            baseUrl: den,
            userId: "u1",
            pin: StoredPin(hash: "hash", salt: "salt"),
        )
        try await stores.locks.insertSubAccount(child)
        let childKey = AccountKey(baseUrl: den, accountId: "sub:sub-1")
        try await stores.items.setFavorite(account: childKey, itemId: "m1", favorite: true)
        try await stores.items.saveChoice(
            account: childKey,
            itemId: "m1",
            choice: StoredChoice(
                versionId: "v1",
                audioId: "2",
                audioLanguage: "jpn",
                subtitleId: nil,
                subtitleLanguage: nil,
            ),
        )

        try await stores.servers.saveUser(
            baseUrl: den,
            userId: "u1",
            userName: "Parent",
            imageUrl: nil,
            accessToken: "token-2",
        )
        try await stores.servers.removeUser(baseUrl: den, userId: "u1")
        var pin = try await stores.locks.pin(baseUrl: den, userId: "u1")
        var subAccounts = try await stores.locks.subAccounts(baseUrl: den, parentUserId: "u1")
        XCTAssertEqual(pin, StoredPin(hash: "hash", salt: "salt"))
        XCTAssertEqual(subAccounts.count, 1)

        try await stores.servers.removeServer(baseUrl: den)
        pin = try await stores.locks.pin(baseUrl: den, userId: "u1")
        subAccounts = try await stores.locks.subAccounts(baseUrl: den, parentUserId: "u1")
        let favorites = try await stores.items.favorites(account: childKey)
        let choice = try await stores.items.choice(account: childKey, itemId: "m1")
        XCTAssertNil(pin)
        XCTAssertTrue(subAccounts.isEmpty)
        XCTAssertTrue(favorites.isEmpty)
        XCTAssertNil(choice)
    }

    func testRemovingASubAccountRemovesItsOwnRowsOnly() async throws {
        let stores = try TestStores()
        let owner = AccountKey(baseUrl: den, accountId: "u1")
        let childKey = AccountKey(baseUrl: den, accountId: "sub:sub-1")
        try await stores.locks.insertSubAccount(child)
        for account in [owner, childKey] {
            try await stores.items.setFavorite(account: account, itemId: "m1", favorite: true)
            try await stores.items.saveChoice(
                account: account,
                itemId: "m1",
                choice: StoredChoice(
                    versionId: "v1",
                    audioId: "2",
                    audioLanguage: "jpn",
                    subtitleId: nil,
                    subtitleLanguage: nil,
                ),
            )
            try await stores.items.saveProgress(
                account: account,
                itemId: "m1",
                positionMs: 1_000,
                played: false,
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
        }

        try await stores.locks.deleteSubAccount(id: "sub-1")

        let gone = try await stores.locks.subAccount(id: "sub-1")
        let childFavorites = try await stores.items.favorites(account: childKey)
        let childChoice = try await stores.items.choice(account: childKey, itemId: "m1")
        let childProgress = try await stores.items.progress(account: childKey)
        let childLink = await first(stores.traktLinks.link(account: childKey))
        let ownerFavorites = try await stores.items.favorites(account: owner)
        let ownerChoice = try await stores.items.choice(account: owner, itemId: "m1")
        let ownerProgress = try await stores.items.progress(account: owner)
        let ownerLink = await first(stores.traktLinks.link(account: owner))
        XCTAssertNil(gone)
        XCTAssertTrue(childFavorites.isEmpty)
        XCTAssertNil(childChoice)
        XCTAssertTrue(childProgress.isEmpty)
        XCTAssertEqual(childLink, .some(nil))
        XCTAssertEqual(ownerFavorites, ["m1"])
        XCTAssertNotNil(ownerChoice)
        XCTAssertEqual(ownerProgress.count, 1)
        XCTAssertEqual(ownerLink??.username, "watcher")
    }

    func testFavoritesAndPicksArePerAccount() async throws {
        let items = try TestStores().items
        let parent = AccountKey(baseUrl: den, accountId: "u1")
        let childKey = AccountKey(baseUrl: den, accountId: "sub:sub-1")
        try await items.setFavorite(account: parent, itemId: "m1", favorite: true)
        try await items.setFavorite(account: childKey, itemId: "m2", favorite: true)
        var parentFavorites = try await items.favorites(account: parent)
        let childFavorites = try await items.favorites(account: childKey)
        XCTAssertEqual(parentFavorites, ["m1"])
        XCTAssertEqual(childFavorites, ["m2"])
        try await items.setFavorite(account: parent, itemId: "m1", favorite: false)
        parentFavorites = try await items.favorites(account: parent)
        XCTAssertTrue(parentFavorites.isEmpty)

        let choice = StoredChoice(
            versionId: "v1",
            audioId: "2",
            audioLanguage: "jpn",
            subtitleId: "5",
            subtitleLanguage: "eng",
        )
        try await items.saveChoice(account: childKey, itemId: "m2", choice: choice)
        let childChoice = try await items.choice(account: childKey, itemId: "m2")
        let parentChoice = try await items.choice(account: parent, itemId: "m2")
        XCTAssertEqual(childChoice, choice)
        XCTAssertNil(parentChoice)
    }
}
