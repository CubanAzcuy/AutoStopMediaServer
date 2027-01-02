import CoreUILogic
import XCTest

final class TabSlotsTests: XCTestCase {
    private let slots = TabSlots(width: 300, count: 3)
    private let mirrored = TabSlots(width: 300, count: 3, rightToLeft: true)

    func testSlotsShareTheWidth() {
        XCTAssertEqual(slots.width(at: 1), 100)
        XCTAssertEqual(slots.pillStart(at: 0), 0)
        XCTAssertEqual(slots.pillStart(at: 1.5), 150)
        XCTAssertEqual(slots.pillStart(at: 2), 200)
        XCTAssertEqual(TabSlots(width: 300, count: 0).width(at: 0), 0)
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

    /// Text-sized tabs with room between them: 60, 100 and 80 wide, middles at 30, 120 and 220.
    private let unequal = TabSlots([
        TabSlot(start: 0, width: 60), TabSlot(start: 70, width: 100),
        TabSlot(start: 180, width: 80),
    ])
    /// The same right to left: the first tab is furthest right, middles at 230, 140 and 40.
    private let unequalMirrored = TabSlots(
        [
            TabSlot(start: 200, width: 60), TabSlot(start: 90, width: 100),
            TabSlot(start: 0, width: 80),
        ],
        rightToLeft: true,
    )

    func testUnequalSlotsGiveThePillEachTabsPlaceAndWidth() {
        XCTAssertEqual(unequal.pillStart(at: 0), 0)
        XCTAssertEqual(unequal.pillStart(at: 1), 70)
        XCTAssertEqual(unequal.pillStart(at: 2), 180)
        XCTAssertEqual(unequal.width(at: 0.5), 80)
        XCTAssertEqual(unequal.pillStart(at: 0.5), 35)
        XCTAssertEqual(unequal.width(at: 1.5), 90)
        XCTAssertEqual(unequal.pillStart(at: 1.5), 125)
    }

    func testUnequalSlotsFollowTheFingerFromMiddleToMiddle() {
        XCTAssertEqual(unequal.position(of: 30), 0)
        XCTAssertEqual(unequal.position(of: 75), 0.5)
        XCTAssertEqual(unequal.position(of: 120), 1)
        XCTAssertEqual(unequal.position(of: 170), 1.5)
        XCTAssertEqual(unequal.position(of: 220), 2)
        XCTAssertEqual(unequal.tab(at: unequal.position(of: 80)), 1)
    }

    func testUnequalSlotsRightToLeft() {
        XCTAssertEqual(unequalMirrored.position(of: 230), 0)
        XCTAssertEqual(unequalMirrored.position(of: 185), 0.5)
        XCTAssertEqual(unequalMirrored.position(of: 140), 1)
        XCTAssertEqual(unequalMirrored.position(of: 90), 1.5)
        XCTAssertEqual(unequalMirrored.position(of: 40), 2)
        XCTAssertEqual(unequalMirrored.pillStart(at: 0), 200)
        XCTAssertEqual(unequalMirrored.pillStart(at: 0.5), 145)
        XCTAssertEqual(unequalMirrored.pillStart(at: 2), 0)
    }

    func testUnequalSlotsPastTheEndsAndBetweenTabs() {
        XCTAssertLessThan(unequal.position(of: -1000), 0)
        XCTAssertGreaterThan(unequal.position(of: -1000), -7.0 / 60)
        XCTAssertGreaterThan(unequal.position(of: 1000), 2)
        XCTAssertLessThan(unequal.position(of: 1000), 2 + 7.0 / 80)
        XCTAssertGreaterThan(unequalMirrored.position(of: -1000), 2)
        XCTAssertLessThan(unequalMirrored.position(of: 1000), 0)
        XCTAssertTrue(unequal.contains(100, tab: 1))
        XCTAssertFalse(unequal.contains(65, tab: 0))
        XCTAssertFalse(unequal.contains(65, tab: 1))
        XCTAssertFalse(unequal.contains(10, tab: 5))
        XCTAssertTrue(unequalMirrored.contains(250, tab: 0))
    }

    func testOneTabAndNone() {
        let alone = TabSlots([TabSlot(start: 0, width: 60)])
        XCTAssertEqual(alone.position(of: 30), 0)
        XCTAssertEqual(alone.tab(at: alone.position(of: 500)), 0)
        XCTAssertEqual(TabSlots([]).position(of: 10), 0)
    }
}
