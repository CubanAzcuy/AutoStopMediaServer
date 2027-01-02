import CoreStorageApi
import SdkApi
import SdkSession
import XCTest

final class CompleteSignInTests: XCTestCase {
    private let server = ServerInfo(name: "Den", version: "10.9", baseUrl: den)
    private let session = Session(
        baseUrl: den,
        accessToken: "token-new",
        user: UserProfile(id: "u1", name: "First", requiresPin: false),
    )

    func testANewSignInSavesTheServerAndUserAndSignsIn() async throws {
        let setup = try SessionSetup()
        let complete = CompleteSignIn(serverStore: setup.servers, signInManager: setup.manager)

        try await complete.newSignIn(kind: .jellyfin, server: server, session: session)

        let saved = try await setup.servers.servers()
        XCTAssertEqual(saved.map(\.name), ["Den"])
        let users = try await setup.servers.users(baseUrl: den)
        XCTAssertEqual(users.map(\.accessToken), ["token-new"])
        XCTAssertEqual(setup.manager.signedIn?.active.displayName, "First")
    }

    func testSigningInAgainKeepsTheUsersRows() async throws {
        let setup = try SessionSetup()
        let complete = CompleteSignIn(serverStore: setup.servers, signInManager: setup.manager)
        try await setup.saveUsers()
        try await setup.locks.savePin(
            baseUrl: den,
            userId: "u1",
            pin: StoredPin(hash: "aa", salt: "bb"),
        )

        try await complete.newSignIn(kind: .jellyfin, server: server, session: session)

        let pin = try await setup.locks.pin(baseUrl: den, userId: "u1")
        XCTAssertEqual(pin, StoredPin(hash: "aa", salt: "bb"))
        let ids = try await setup.userIds()
        XCTAssertEqual(ids, ["u1", "u2"])
    }

    func testASessionWithoutAUserSignsInWithoutSavingOne() async throws {
        let setup = try SessionSetup()
        let complete = CompleteSignIn(serverStore: setup.servers, signInManager: setup.manager)

        try await complete.newSignIn(
            kind: .jellyfin,
            server: server,
            session: Session(baseUrl: den, accessToken: "token-new", user: nil),
        )

        let users = try await setup.servers.users(baseUrl: den)
        XCTAssertTrue(users.isEmpty)
        XCTAssertNotNil(setup.manager.signedIn)
    }

    func testASavedUserPickedAgainIsTheLastOneUsed() async throws {
        let setup = try SessionSetup()
        let complete = CompleteSignIn(serverStore: setup.servers, signInManager: setup.manager)
        try await setup.saveUsers()
        let saved = try await setup.servers.server(baseUrl: den)
        let users = try await setup.servers.users(baseUrl: den)

        try await complete.savedUser(
            server: XCTUnwrap(saved),
            user: XCTUnwrap(users.first { $0.userId == "u2" }),
        )

        let last = try await setup.servers.lastSession()
        XCTAssertEqual(last?.user.userId, "u2")
        XCTAssertEqual(setup.manager.signedIn?.active.session.accessToken, "token-two")
    }
}
