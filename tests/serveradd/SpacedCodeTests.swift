import XCTest

@testable import FeatureServerAddImpl

final class SpacedCodeTests: XCTestCase {
    func testACodeIsSpacedToBeReadAcrossARoom() {
        XCTAssertEqual(spacedOut("K7Q2M9"), "K 7 Q 2 M 9")
        XCTAssertEqual(spacedOut(""), "")
    }
}
