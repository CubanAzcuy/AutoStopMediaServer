import CoreStorageApi
import DataAccountApi
import SdkApi
import SdkSession
import XCTest

final class AccountRepositoryTests: XCTestCase {
    func testAccountsListsServersUsersPinsAndSubAccounts() async throws {
        let setup = try AccountSetup()
        try await setup.saveUsers()
        try await setup.servers.saveServer(
            baseUrl: "http://empty.media.example",
            kind: .jellyfin,
            name: "Empty",
        )
        try await setup.signInAsFirstOwner()
        try await setup.owners.setPin("1234")
        let child = try await setup.owners.addSubAccount(name: "Child", pin: "1111", maxAge: 6)

        let accounts = try await setup.accounts.accounts()

        XCTAssertEqual(accounts.count, 3)
        let first = try XCTUnwrap(accounts.first { $0.server.baseUrl == den })
        XCTAssertEqual(first.users.map(\.hasPin), [true])
        XCTAssertEqual(first.users.map(\.subAccounts), [[child]])
        XCTAssertEqual(accounts.first { $0.server.name == "Empty" }?.users, [])
    }

    func testAUserWithoutAPinSignsInAtOnce() async throws {
        let setup = try AccountSetup()
        try await setup.saveUsers()
        let second = try await setup.saved(attic)

        let result = try await setup.accounts.signIn(
            server: second.server,
            user: second.user,
            subAccount: nil,
            pin: nil,
        )

        XCTAssertEqual(result, .signedIn)
        XCTAssertEqual(setup.signInManager.started.map(\.accountId), ["u2"])
    }

    func testAUsersPinIsAskedForAndChecked() async throws {
        let setup = try AccountSetup()
        try await setup.saveUsers()
        try await setup.signInAsFirstOwner()
        try await setup.owners.setPin("1234")
        let first = try await setup.saved(den)

        let asked = try await setup.accounts.signIn(
            server: first.server,
            user: first.user,
            subAccount: nil,
            pin: nil,
        )
        let wrong = try await setup.accounts.signIn(
            server: first.server,
            user: first.user,
            subAccount: nil,
            pin: "4321",
        )
        let right = try await setup.accounts.signIn(
            server: first.server,
            user: first.user,
            subAccount: nil,
            pin: "1234",
        )

        XCTAssertEqual([asked, wrong, right], [.pinNeeded, .wrongPin, .signedIn])
    }

    func testSigningInToASubAccountChecksItsPin() async throws {
        let setup = try AccountSetup()
        try await setup.saveUsers()
        try await setup.signInAsFirstOwner()
        try await setup.owners.setPin("1234")
        let child = try await setup.owners.addSubAccount(name: "Child", pin: "1111", maxAge: nil)
        let first = try await setup.saved(den)

        let asked = try await setup.accounts.signIn(
            server: first.server,
            user: first.user,
            subAccount: child,
            pin: nil,
        )
        let parents = try await setup.accounts.signIn(
            server: first.server,
            user: first.user,
            subAccount: child,
            pin: "1234",
        )
        let right = try await setup.accounts.signIn(
            server: first.server,
            user: first.user,
            subAccount: child,
            pin: "1111",
        )

        XCTAssertEqual([asked, parents, right], [.pinNeeded, .wrongPin, .signedIn])
        guard case .subAccount(let session) = setup.signInManager.started.last else {
            return XCTFail("not a sub account's session")
        }
        XCTAssertEqual(AccountSession.subAccount(session).accountId, "sub:\(child.id)")
        XCTAssertNil(session.subAccount.maxAge)
    }

    func testATimedSubAccountIsAskedHowLong() async throws {
        let setup = try AccountSetup()
        try await setup.saveUsers()
        try await setup.signInAsFirstOwner()
        try await setup.owners.setPin("1234")
        let child = try await setup.owners.addSubAccount(
            name: "Child",
            pin: "1111",
            maxAge: 6,
            look: .grid,
            timed: true,
        )
        let first = try await setup.saved(den)

        let asked = try await setup.accounts.signIn(
            server: first.server,
            user: first.user,
            subAccount: child,
            pin: "1111",
        )
        let timed = try await setup.accounts.signIn(
            server: first.server,
            user: first.user,
            subAccount: child,
            pin: "1111",
            allowance: .seconds(1800),
        )

        XCTAssertEqual([asked, timed], [.timeNeeded, .signedIn])
        let session = try XCTUnwrap(setup.signInManager.started.last)
        XCTAssertEqual(session.timeAllowance, .seconds(1800))
        XCTAssertEqual(session.look, .grid)
        XCTAssertEqual(session.ageLimit, 6)
    }

    func testOnceThereAreChildProfilesAUserWithNoPinNeedsAParentsPin() async throws {
        let setup = try AccountSetup()
        try await setup.saveUsers()
        let none = try await setup.accounts.checkParentPin(nil)
        XCTAssertEqual(none, .passed)
        try await setup.signInAsFirstOwner()
        try await setup.owners.setPin("1234")
        _ = try await setup.owners.addSubAccount(name: "Child", pin: "1111", maxAge: 6)
        let second = try await setup.saved(attic)
        let startedBefore = setup.signInManager.started.count

        let needed = try await setup.accounts.checkParentPin(nil)
        let childs = try await setup.accounts.checkParentPin("1111")
        let parents = try await setup.accounts.checkParentPin("1234")
        XCTAssertEqual([needed, childs, parents], [.needed, .wrong, .passed])
        let asked = try await setup.accounts.signIn(
            server: second.server,
            user: second.user,
            subAccount: nil,
            pin: nil,
        )
        let wrong = try await setup.accounts.signIn(
            server: second.server,
            user: second.user,
            subAccount: nil,
            pin: "1111",
        )
        XCTAssertEqual([asked, wrong], [.parentPinNeeded, .wrongPin])
        XCTAssertEqual(setup.signInManager.started.count, startedBefore)
        let right = try await setup.accounts.signIn(
            server: second.server,
            user: second.user,
            subAccount: nil,
            pin: "1234",
        )
        XCTAssertEqual(right, .signedIn)
        XCTAssertEqual(setup.signInManager.started.last?.accountId, "u2")
    }

    func testWrongParentPinsLockOutUntilTheWaitIsOver() async throws {
        let setup = try AccountSetup()
        try await setup.saveUsers()
        try await setup.signInAsFirstOwner()
        try await setup.owners.setPin("1234")
        _ = try await setup.owners.addSubAccount(name: "Child", pin: "1111", maxAge: 6)
        let second = try await setup.saved(attic)

        for _ in 0..<4 {
            let result = try await setup.accounts.signIn(
                server: second.server,
                user: second.user,
                subAccount: nil,
                pin: "0000",
            )
            XCTAssertEqual(result, .wrongPin)
        }
        let fifth = try await setup.accounts.signIn(
            server: second.server,
            user: second.user,
            subAccount: nil,
            pin: "0000",
        )
        let right = try await setup.accounts.signIn(
            server: second.server,
            user: second.user,
            subAccount: nil,
            pin: "1234",
        )
        XCTAssertEqual(
            [fifth, right],
            [.lockedOut(wait: .seconds(30)), .lockedOut(wait: .seconds(30))],
        )
        setup.clock.advance(.seconds(30))
        let later = try await setup.accounts.signIn(
            server: second.server,
            user: second.user,
            subAccount: nil,
            pin: "1234",
        )
        XCTAssertEqual(later, .signedIn)
    }
}
