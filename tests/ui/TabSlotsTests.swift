import CoreUILogic
import XCTest

final class TabSlotsTests: XCTestCase {
    private let slots = TabSlots(width: 300, count: 3)
    private let mirrored = TabSlots(width: 300, count: 3, rightToLeft: true)

    func testSlotsShareTheWidth() {
        XCTAssertEqual(slots.slotWidth, 100)
        XCTAssertEqual(slots.pillStart(at: 0), 0)
        XCTAssertEqual(slots.pillStart(at: 1.5), 150)
        XCTAssertEqual(slots.pillStart(at: 2), 200)
        XCTAssertEqual(TabSlots(width: 300, count: 0).slotWidth, 0)
    }

    func testRightToLeftStartsAtTheRight() {
        XCTAssertEqual(mirrored.pillStart(at: 0), 200)
        XCTAssertEqual(mirrored.pillStart(at: 2), 0)
        XCTAssertEqual(mirrored.position(of: 250), 0)
        XCTAssertEqual(mirrored.position(of: 150), 1)
    }

    func testPositionFollowsTheFingerBetweenTheMiddles() {
        XCTAssertEqual(slots.position(of: 50), 0)
        XCTAssertEqual(slots.position(of: 150), 1)
        XCTAssertEqual(slots.position(of: 200), 1.5)
        XCTAssertEqual(slots.position(of: 250), 2)
    }

    func testPastAnEndThePillGivesOnlyALittle() {
        let before = slots.position(of: -1000)
        let after = slots.position(of: 1000)
        XCTAssertLessThan(before, 0)
        XCTAssertGreaterThan(before, -0.07)
        XCTAssertGreaterThan(after, 2)
        XCTAssertLessThan(after, 2.07)
        XCTAssertLessThan(slots.pillStart(at: before), 0)
    }

    func testNearestTabStaysInTheBar() {
        XCTAssertEqual(slots.tab(at: -0.05), 0)
        XCTAssertEqual(slots.tab(at: 0.49), 0)
        XCTAssertEqual(slots.tab(at: 0.51), 1)
        XCTAssertEqual(slots.tab(at: 2.06), 2)
    }

    func testWhichTabAPlaceIsOn() {
        XCTAssertTrue(slots.contains(10, tab: 0))
        XCTAssertFalse(slots.contains(110, tab: 0))
        XCTAssertTrue(slots.contains(110, tab: 1))
        XCTAssertTrue(mirrored.contains(250, tab: 0))
    }
}
