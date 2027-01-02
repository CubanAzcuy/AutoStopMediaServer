import CoreStorageApi
import SdkApi
import SdkSession
import SwiftMultiplatformHttp
import XCTest

final class SignInManagerTests: XCTestCase {
    func testTheLastUsedUserIsResumedAtStart() async throws {
        let setup = try SessionSetup()
        try await setup.saveUsers()
        let resumed = await setup.manager.resumeLastSession()
        XCTAssertTrue(resumed)
        XCTAssertEqual(setup.manager.signedIn?.active.accountId, "u1")
        XCTAssertEqual(setup.manager.signedIn?.active.session.accessToken, "token-one")
    }

    func testNothingSavedResumesNobody() async throws {
        let setup = try SessionSetup()
        let resumed = await setup.manager.resumeLastSession()
        XCTAssertFalse(resumed)
        XCTAssertNil(setup.manager.signedIn)
    }

    func testAUserWithAPinIsntResumed() async throws {
        let setup = try SessionSetup()
        try await setup.saveUsers()
        try await setup.locks.savePin(
            baseUrl: den,
            userId: "u1",
            pin: StoredPin(hash: "aa", salt: "bb"),
        )
        let resumed = await setup.manager.resumeLastSession()
        XCTAssertFalse(resumed)
        XCTAssertNil(setup.manager.signedIn)
    }

    func testNobodyIsResumedOnceTheDeviceHasAChildProfile() async throws {
        let setup = try SessionSetup()
        try await setup.saveUsers()
        // The second user's child; the first, used last, has no PIN.
        try await setup.locks.insertSubAccount(
            StoredSubAccount(
                id: "sub-1",
                baseUrl: den,
                parentUserId: "u2",
                name: "Child",
                maxAge: 6,
                pin: StoredPin(hash: "aa", salt: "bb"),
                createdAtMillis: 0,
                lastUsedAtMillis: 0,
            )
        )
        let resumed = await setup.manager.resumeLastSession()
        XCTAssertFalse(resumed)
        XCTAssertNil(setup.manager.signedIn)
    }

    func testResumingWhileSignedInKeepsTheSession() async throws {
        let setup = try SessionSetup()
        try await setup.saveUsers()
        await setup.manager.signIn(setup.owner("u2"))
        let graph = setup.manager.signedIn
        let resumed = await setup.manager.resumeLastSession()
        XCTAssertTrue(resumed)
        XCTAssertTrue(setup.manager.signedIn === graph)
    }

    func testSigningOutEndsTheSessionAndNothingIsResumed() async throws {
        let setup = try SessionSetup()
        try await setup.saveUsers()
        await setup.manager.signIn(setup.owner("u1"))
        let graph = try XCTUnwrap(setup.manager.signedIn)

        await setup.manager.signOut(notice: "Time's up")

        XCTAssertFalse(graph.sessionScope.isActive)
        XCTAssertEqual(setup.manager.signOutNotice, "Time's up")
        let resumed = await setup.manager.resumeLastSession()
        XCTAssertFalse(resumed)
        XCTAssertNil(setup.manager.signedIn)
        await setup.manager.signIn(setup.owner("u1"))
        XCTAssertNil(setup.manager.signOutNotice)
    }

    func testSigningInAgainIsANewGraphAndCancelsTheLastOnesWork() async throws {
        let setup = try SessionSetup()
        await setup.manager.signIn(setup.owner("u1"))
        let first = try XCTUnwrap(setup.manager.signedIn)
        let cancelled = expectation(description: "cancelled")
        first.sessionScope.launch {
            try? await Task.sleep(for: .seconds(60))
            cancelled.fulfill()
        }

        await setup.manager.signIn(setup.owner("u1"))

        await fulfillment(of: [cancelled], timeout: 5)
        XCTAssertFalse(setup.manager.signedIn === first)
        XCTAssertTrue(setup.manager.signedIn?.sessionScope.isActive == true)
    }

    func testARejectedTokenForgetsTheUserSignsOutAndSaysWhere() async throws {
        let setup = try SessionSetup()
        try await setup.saveUsers()
        let session = setup.owner("u1")
        await setup.manager.signIn(session)
        var kickedOut = setup.manager.observeKickedOut().makeAsyncIterator()

        await setup.manager.rejected(session)

        let address = await kickedOut.next()
        XCTAssertEqual(address, den)
        XCTAssertNil(setup.manager.signedIn)
        let left = try await setup.userIds()
        XCTAssertEqual(left, ["u2"])
        let resumed = await setup.manager.resumeLastSession()
        XCTAssertFalse(resumed)
    }

    func testALateRejectionOfAnotherSessionIsIgnored() async throws {
        let setup = try SessionSetup()
        try await setup.saveUsers()
        await setup.manager.signIn(setup.owner("u2"))

        await setup.manager.rejected(setup.owner("u1"))

        XCTAssertEqual(setup.manager.signedIn?.active.accountId, "u2")
        let left = try await setup.userIds()
        XCTAssertEqual(left, ["u1", "u2"])
    }

    func testA401FromTheSessionsLibraryEndsTheSession() async throws {
        let setup = try SessionSetup { _ in FakeHttp.Reply("", status: 401) }
        // Jellyfin's user ids are UUIDs.
        let userId = "00000000-0000-0000-0000-000000000001"
        try await setup.servers.saveServer(baseUrl: den, kind: .jellyfin, name: "Den")
        try await setup.servers.saveUser(
            baseUrl: den,
            userId: userId,
            userName: "First",
            imageUrl: nil,
            accessToken: "token-one",
        )
        await setup.manager.signIn(setup.owner(userId))
        let library = try XCTUnwrap(setup.manager.signedIn).library

        let result = await library.libraries()

        XCTAssertEqual(result.errorOrNil, .unauthorized)
        XCTAssertNil(setup.manager.signedIn)
        let left = try await setup.userIds()
        XCTAssertEqual(left, [])
    }

    func testTheSignedInSessionIsObservableFromTheCurrentValue() async throws {
        let setup = try SessionSetup()
        var sessions = setup.manager.observeSignedIn().makeAsyncIterator()
        let nobody = await sessions.next()
        XCTAssertEqual(nobody, .some(nil))
        await setup.manager.signIn(setup.owner("u1"))
        let next = await sessions.next()
        XCTAssertEqual(next??.active.accountId, "u1")
    }

    func testPlexPicturesGetTheTokenOnlyWhileSignedInAndOnlyOnThatServer() async throws {
        let setup = try SessionSetup()
        await setup.manager.signIn(setup.owner("u1", kind: .plex))
        XCTAssertEqual(
            setup.serverAuth.headersFor(url: "\(den)/library/metadata/1/thumb/2"),
            ["X-Plex-Token": "token-u1"],
        )
        XCTAssertEqual(setup.serverAuth.headersFor(url: "http://other.media.example/a"), [:])
        await setup.manager.signOut()
        XCTAssertEqual(setup.serverAuth.headersFor(url: "\(den)/a"), [:])
    }

    func testJellyfinPicturesGetNothingAndARejectionClearsTheHeaders() async throws {
        let setup = try SessionSetup()
        await setup.manager.signIn(setup.owner("u1"))
        XCTAssertEqual(setup.serverAuth.headersFor(url: "\(den)/a"), [:])
        let plex = setup.owner("u1", kind: .plex)
        await setup.manager.signIn(plex)
        await setup.manager.rejected(plex)
        XCTAssertEqual(setup.serverAuth.headersFor(url: "\(den)/a"), [:])
    }
}
