import CoreUILogic
import XCTest

final class RowCentreTests: XCTestCase {
    func testTheCardNearestTheMiddleIsTheCentredOne() {
        // A row 400 wide with 50 of padding before it: cards of 300 with gaps of 10.
        let slots = [
            RowSlot(index: 6, offset: -310, size: 300), RowSlot(index: 7, offset: 0, size: 300),
            RowSlot(index: 8, offset: 310, size: 300),
        ]
        XCTAssertEqual(centredIndex(slots, start: -50, end: 350), 7)
    }

    func testACardPartWayAcrossStillNamesTheNearer() {
        let slots = [
            RowSlot(index: 2, offset: -200, size: 300), RowSlot(index: 3, offset: 110, size: 300),
        ]
        XCTAssertEqual(centredIndex(slots, start: -50, end: 350), 3)
        XCTAssertEqual(
            centredIndex(
                [
                    RowSlot(index: 2, offset: -120, size: 300),
                    RowSlot(index: 3, offset: 190, size: 300),
                ],
                start: -50,
                end: 350,
            ),
            2,
        )
    }

    func testASlowFlickCountsAsNone() {
        XCTAssertEqual(flickSpeed(900, least: 1200), 0)
        XCTAssertEqual(flickSpeed(-900, least: 1200), 0)
        XCTAssertEqual(flickSpeed(1500, least: 1200), 1500)
        XCTAssertEqual(flickSpeed(-1500, least: 1200), -1500)
    }

    func testAnEmptyRowHasNone() {
        XCTAssertNil(centredIndex([], start: 0, end: 400))
    }
}
