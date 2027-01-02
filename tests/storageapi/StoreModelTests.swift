import CoreStorageApi
import XCTest

final class StoreModelTests: XCTestCase {
    func testTheSavedNamesOfContentAreasAreKotlins() {
        XCTAssertEqual(
            ContentArea.allCases.map(\.rawValue),
            [
                "PositiveMessages", "PositiveRoleModels", "DiverseRepresentations", "Violence",
                "Sex", "Language", "Consumerism", "DrinkingDrugsSmoking",
            ],
        )
    }

    func testDefaults() {
        let account = StoredSubAccount(
            id: "s",
            baseUrl: "http://x",
            parentUserId: "u",
            name: "kid",
            maxAge: nil,
            pin: StoredPin(hash: "h", salt: "s"),
            createdAtMillis: 1,
            lastUsedAtMillis: 1,
        )
        XCTAssertEqual(account.look, "simple")
        XCTAssertFalse(account.timed)
    }
}
