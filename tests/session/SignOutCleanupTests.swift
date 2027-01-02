import CoreStorageApi
import CoreStorageImpl
import SdkApi
import SdkSession
import XCTest

/// What goes at sign-out where the app forgets the server (the web app), and what stays elsewhere.
final class SignOutCleanupTests: XCTestCase {
    private let other = "http://attic.media.example"

    /// Set when the app is told to forget the rest; `removed` counts the servers that went.
    private final class Forgotten: @unchecked Sendable {
        var all = false
        var removed = 0
    }

    private func forgetting(_ forgotten: Forgotten) throws -> SessionSetup {
        try SessionSetup(cleanup: { servers in
            ForgetsSignedOutServer(serverStore: servers, removed: { forgotten.removed += 1 }) {
                forgotten.all = true
            }
        })
    }

    func testAnOwnerSigningOutForgetsTheServerAndWithTheLastOneEverything() async throws {
        let forgotten = Forgotten()
        let setup = try forgetting(forgotten)
        try await setup.saveUsers()
        await setup.manager.signIn(setup.owner("u1"))

        await setup.manager.signOut(notice: nil)

        let hasServers = try await setup.servers.hasServers()
        let users = try await setup.userIds()
        XCTAssertFalse(hasServers)
        XCTAssertEqual(users, [])
        XCTAssertTrue(forgotten.all)
        XCTAssertEqual(forgotten.removed, 1)
    }

    func testAnotherServerKeepsTheRest() async throws {
        let forgotten = Forgotten()
        let setup = try forgetting(forgotten)
        try await setup.saveUsers()
        try await setup.servers.saveServer(baseUrl: other, kind: .jellyfin, name: "Attic")
        await setup.manager.signIn(setup.owner("u1"))

        await setup.manager.signOut(notice: nil)

        let left = try await setup.servers.servers().map(\.baseUrl)
        XCTAssertEqual(left, [other])
        XCTAssertFalse(forgotten.all)
        XCTAssertEqual(
            forgotten.removed,
            1,
            "what was kept of the removed server goes, though another stays",
        )
    }

    func testASessionTheAppEndsKeepsTheServer() async throws {
        let forgotten = Forgotten()
        let setup = try forgetting(forgotten)
        try await setup.saveUsers()
        await setup.manager.signIn(setup.owner("u1"))

        await setup.manager.signOut(notice: "Time's up")

        let users = try await setup.userIds()
        XCTAssertEqual(users, ["u1", "u2"])
        XCTAssertFalse(forgotten.all)
        XCTAssertEqual(forgotten.removed, 0)
    }

    func testAnAppOfItsOwnKeepsSavedSignIns() async throws {
        let setup = try SessionSetup()
        try await setup.saveUsers()
        await setup.manager.signIn(setup.owner("u1"))

        await setup.manager.signOut(notice: nil)

        let users = try await setup.userIds()
        XCTAssertEqual(users, ["u1", "u2"])
    }
}
