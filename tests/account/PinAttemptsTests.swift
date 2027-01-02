import CoreStorageApi
import DataAccountImpl
import XCTest

final class PinAttemptsTests: XCTestCase {
    private let clock = HandClock()
    private lazy var attempts = PinAttempts(accountClock: clock)
    private let first = AccountKey(baseUrl: den, accountId: "u1")

    private func wrong() -> PinAttempt { attempts.attempt(first) { false } }

    private func right() -> PinAttempt { attempts.attempt(first) { true } }

    func testTheFifthWrongTryInARowLocksEvenTheRightPinOut() {
        for _ in 0..<4 { XCTAssertEqual(wrong(), .wrong) }
        XCTAssertEqual(wrong(), .locked(wait: .seconds(30)))
        clock.advance(.seconds(10))
        XCTAssertEqual(right(), .locked(wait: .seconds(20)))
        XCTAssertNil(
            attempts.lockedFor(AccountKey(baseUrl: den, accountId: "u2")),
            "another account isn't",
        )
        clock.advance(.seconds(20))
        XCTAssertEqual(right(), .right)
    }

    func testTheWaitDoublesUpToAQuarterHour() {
        for seconds in [30, 60, 120, 240, 480, 900, 900] {
            for _ in 0..<4 { XCTAssertEqual(wrong(), .wrong) }
            XCTAssertEqual(wrong(), .locked(wait: .seconds(seconds)))
            clock.advance(.seconds(seconds))
        }
    }

    func testARightPinStartsOver() {
        for _ in 0..<4 { _ = wrong() }
        _ = right()
        for _ in 0..<4 { XCTAssertEqual(wrong(), .wrong) }
    }
}
