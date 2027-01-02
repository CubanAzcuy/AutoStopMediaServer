import CoreStorageApi
import DataAccountApi
import SdkApi
import SdkSession
import XCTest

final class SubAccountRepositoryTests: XCTestCase {
    /// The first owner signed in, on saved users.
    private func signedInSetup() async throws -> AccountSetup {
        let setup = try AccountSetup()
        try await setup.saveUsers()
        try await setup.signInAsFirstOwner()
        return setup
    }

    private func assertThrows(_ expected: SubAccountError, _ work: () async throws -> Void) async {
        do {
            try await work()
            XCTFail("expected \(expected)")
        } catch {
            XCTAssertEqual(error as? SubAccountError, expected)
        }
    }

    func testTheOwnersPinIsHashedAndChecked() async throws {
        let setup = try await signedInSetup()
        let anything = try await setup.owners.checkPin("0000")
        XCTAssertTrue(anything, "no PIN: anything goes")
        try await setup.owners.setPin("1234")
        let has = try await setup.owners.hasPin()
        XCTAssertTrue(has)
        let saved = try await setup.locks.pin(baseUrl: den, userId: "u1")
        XCTAssertNotEqual(saved?.hash, "1234", "never kept as typed")
        XCTAssertEqual(saved?.hash.count, 64)
        XCTAssertEqual(saved?.salt.count, 32)
        let right = try await setup.owners.checkPin("1234")
        let wrong = try await setup.owners.checkPin("4321")
        XCTAssertEqual([right, wrong], [true, false])
    }

    func testAPinIsFourDigits() async throws {
        let setup = try await signedInSetup()
        for pin in ["123", "12345", "12a4", "١٢٣٤"] {
            await assertThrows(.invalidPin) { try await setup.owners.setPin(pin) }
        }
    }

    func testWrongTriesAtTheOwnersPinLockIt() async throws {
        let setup = try await signedInSetup()
        try await setup.owners.setPin("1234")
        for _ in 0..<5 { _ = try await setup.owners.checkPin("0000") }
        XCTAssertEqual(setup.owners.pinLockedFor(), .seconds(30))
        let locked = try await setup.owners.checkPin("1234")
        XCTAssertFalse(locked)
        setup.clock.advance(.seconds(30))
        XCTAssertNil(setup.owners.pinLockedFor())
    }

    func testSubAccountsNeedTheOwnersPinCanBeChangedAndRemoved() async throws {
        let setup = try await signedInSetup()
        await assertThrows(.ownerNeedsPin) {
            _ = try await setup.owners.addSubAccount(name: "Child", pin: "1111", maxAge: 6)
        }
        try await setup.owners.setPin("1234")
        await assertThrows(.missingName) {
            _ = try await setup.owners.addSubAccount(name: "  ", pin: "1111", maxAge: 6)
        }
        let one = try await setup.owners.addSubAccount(name: " One ", pin: "1111", maxAge: 6)
        setup.clock.advance(.seconds(1))
        let two = try await setup.owners.addSubAccount(name: "Two", pin: "2222", maxAge: nil)
        try await setup.owners.setMaxAge(id: one.id, maxAge: 10)
        try await setup.owners.setLook(id: one.id, look: .full)
        try await setup.owners.setTimed(id: one.id, timed: true)
        let both = try await setup.owners.subAccounts()
        XCTAssertEqual(
            both,
            [
                SubAccount(id: one.id, name: "One", maxAge: 10, look: .full, timed: true),
                SubAccount(id: two.id, name: "Two", maxAge: nil),
            ],
        )

        try await setup.owners.remove(id: one.id)

        let left = try await setup.owners.subAccounts()
        XCTAssertEqual(left.map(\.name), ["Two"])
    }

    func testASubAccountsSessionCantManageAnything() async throws {
        let setup = try await signedInSetup()
        try await setup.owners.setPin("1234")
        let first = try await setup.saved(den)
        let owner = PrimaryAccountOwner(server: first.server, user: first.user)
        await setup.signInManager.signIn(
            .subAccount(
                SubAccountSession(
                    owner: owner,
                    subAccount: SubProfile(id: "sub-1", name: "Child", maxAge: 6),
                )
            )
        )

        XCTAssertFalse(setup.owners.canManage)
        await assertThrows(.notOwner) { try await setup.owners.setPin("0000") }
        let none = try await setup.owners.subAccounts()
        XCTAssertTrue(none.isEmpty)
    }

    func testAnotherOwnersSubAccountIsLeftAlone() async throws {
        let setup = try await signedInSetup()
        try await setup.owners.setPin("1234")
        let child = try await setup.owners.addSubAccount(name: "Child", pin: "1111", maxAge: 6)
        let second = try await setup.saved(attic)
        await setup.signInManager.signIn(
            .owner(PrimaryAccountOwner(server: second.server, user: second.user))
        )

        await assertThrows(.notOwnersSubAccount) { try await setup.owners.remove(id: child.id) }
    }
}
