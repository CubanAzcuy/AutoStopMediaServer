import CoreStorageApi
import DataAccountApi
import SdkApi
import XCTest

/// Keeps what the short forms of the calls pass on.
private final class FakeAccounts: AccountRepository, @unchecked Sendable {
    var allowances: [Duration?] = []
    var signingIn: [SavedUser?] = []

    func accounts() async throws -> [ServerAccounts] { [] }

    func signIn(
        server: SavedServer,
        user: SavedUser,
        subAccount: SubAccount?,
        pin: String?,
        allowance: Duration?,
    ) async throws -> SignInResult {
        allowances.append(allowance)
        return .signedIn
    }

    func checkParentPin(_ pin: String?, signingInAs: SavedUser?) async throws -> ParentPinCheck {
        signingIn.append(signingInAs)
        return .needed
    }
}

final class AccountContractTests: XCTestCase {
    func testTheShortFormsPassNil() async throws {
        let accounts = FakeAccounts()
        let server = SavedServer(
            baseUrl: "http://x",
            kind: .jellyfin,
            name: "Home",
            addedAtMillis: 0,
            lastUsedAtMillis: 0,
        )
        let user = SavedUser(
            baseUrl: "http://x",
            userId: "u",
            userName: "Me",
            imageUrl: nil,
            accessToken: "t",
            lastUsedAtMillis: 0,
        )
        let result = try await accounts.signIn(
            server: server,
            user: user,
            subAccount: nil,
            pin: nil,
        )
        let check = try await accounts.checkParentPin("0000")
        XCTAssertEqual(result, .signedIn)
        XCTAssertEqual(check, .needed)
        XCTAssertEqual(accounts.allowances, [nil])
        XCTAssertEqual(accounts.signingIn, [nil])
    }

    func testTheSavedLooks() {
        XCTAssertEqual(SubAccountLook.allCases.map(\.rawValue), ["full", "simple", "grid"])
        XCTAssertEqual(SubAccount(id: "s", name: "kid", maxAge: nil).look, .simple)
    }
}
