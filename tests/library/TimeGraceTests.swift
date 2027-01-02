import DataLibraryApi
import XCTest

final class TimeGraceTests: XCTestCase {
    func testTheGraceAtEachPoint() {
        let expected = [10: 2, 15: 3, 30: 5, 60: 7, 90: 9, 105: 11, 120: 13, 180: 15, 360: 28]
        for (left, grace) in expected {
            XCTAssertEqual(TimeGrace.of(minutes(left)), minutes(grace), "at \(left) min")
        }
    }

    func testBetweenPointsItsInBetween() {
        XCTAssertEqual(TimeGrace.of(minutes(45)), minutes(6))
        XCTAssertEqual(TimeGrace.of(.zero), .zero)
        XCTAssertEqual(TimeGrace.of(minutes(5)), minutes(1))
    }

    func testRewindingIsOnlyOffForATimedAccountLowOnTime() {
        XCTAssertTrue(TimeGrace.canRewind(.unlimited))
        XCTAssertTrue(TimeGrace.canRewind(.active(minutesLeft: 6)))
        XCTAssertFalse(TimeGrace.canRewind(.active(minutesLeft: 5)))
        XCTAssertFalse(TimeGrace.canRewind(.active(minutesLeft: 0)))
        XCTAssertFalse(TimeGrace.canRewind(.ended(.noTimeLeft)))
    }

    func testAFilmALittleOverTheTimeLeftFits() {
        XCTAssertTrue(TimeGrace.fits(minutes(99), minutes(90)))
        XCTAssertFalse(TimeGrace.fits(minutes(100), minutes(90)))
    }
}
