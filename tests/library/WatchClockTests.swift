import DataLibraryApi
import SdkSession
import XCTest

@testable import DataLibraryImpl

final class WatchClockTests: XCTestCase {
    /// A timed account with 30 minutes, signed in.
    private func timed() async throws -> (setup: LibrarySetup, clock: DefaultWatchClock) {
        let setup = try await LibrarySetup()
        let session = setup.signIn(
            FakeLibraryApi(),
            as: childSession(maxAge: 8, allowance: minutes(30)),
        )
        // swiftlint:disable:next force_cast - a test: a crash is a failure
        return (setup, session.watchClock as! DefaultWatchClock)
    }

    func testOnlyTimeSpentWatchingCounts() async throws {
        let (setup, clock) = try await timed()
        clock.played(playback(.started, 0))
        // 20 minutes of reports, 30 seconds apart.
        for _ in 0..<40 {
            setup.clock.advance(.seconds(30))
            clock.played(playback(.progress, 0))
        }
        XCTAssertEqual(clock.session, .active(minutesLeft: 10))
        // A gap longer than a minute (paused in the background) isn't counted.
        setup.clock.advance(minutes(5))
        clock.played(playback(.progress, 0))
        XCTAssertEqual(clock.session, .active(minutesLeft: 10))
    }

    func testAnEndedSessionNobodyPressesOkOnIsSignedOut() async throws {
        let (setup, clock) = try await timed()
        clock.nothingFits()
        XCTAssertEqual(clock.session, .ended(.nothingFits))

        setup.clock.advance(minutes(16))
        // Opening pages after the end doesn't put it off.
        clock.picked()

        try await eventually("signed out") { setup.signInManager.signedOut.count == 1 }
        XCTAssertEqual(
            setup.signInManager.signedOut,
            ["Signed out after 15 minutes without picking anything"],
        )
    }

    func testStoppedEndsTheTitleWithoutAddingTime() async throws {
        let (setup, clock) = try await timed()
        clock.played(playback(.started, 0))

        setup.clock.advance(minutes(16))
        try await Task.sleep(for: .milliseconds(50))
        // In a title: not idle.
        XCTAssertEqual(setup.signInManager.signedOut.count, 0)

        clock.stopped()
        XCTAssertEqual(clock.session, .active(minutesLeft: 30))
        try await eventually("signed out") { setup.signInManager.signedOut.count == 1 }
    }

    func testTheTitlePlayingFinishesBeforeTheTimeIsUp() async throws {
        let (setup, clock) = try await timed()
        clock.played(playback(.started, 0))
        for _ in 0..<70 {
            setup.clock.advance(.seconds(30))
            clock.played(playback(.progress, 0))
        }
        XCTAssertEqual(clock.session, .active(minutesLeft: 0))
        XCTAssertFalse(clock.fits(minutes(1)))

        clock.played(playback(.stopped, 0))

        XCTAssertEqual(clock.session, .ended(.noTimeLeft))
    }

    func testTheSessionIsObserved() async throws {
        let (_, clock) = try await timed()
        var values = clock.observeSession().makeAsyncIterator()
        let first = await values.next()
        clock.nothingFits()
        let second = await values.next()

        XCTAssertEqual(first, .active(minutesLeft: 30))
        XCTAssertEqual(second, .ended(.nothingFits))
    }

    func testAnUntimedAccountIsNeverEnded() async throws {
        let setup = try await LibrarySetup()
        let clock = setup.signIn(FakeLibraryApi(), as: ownerSession()).watchClock

        clock.nothingFits()
        clock.stopped()
        clock.end(why: "leaving")

        XCTAssertEqual(clock.session, .unlimited)
        XCTAssertTrue(clock.fits(minutes(600)))
        XCTAssertEqual(setup.signInManager.signedOut.count, 0)
    }

    func testAClockOfASessionThatIsGoneDoesNothing() async throws {
        let (setup, clock) = try await timed()
        _ = setup.signIn(FakeLibraryApi(), as: ownerSession())

        clock.nothingFits()
        clock.end(why: "late")
        setup.clock.advance(minutes(20))
        try await Task.sleep(for: .milliseconds(30))

        XCTAssertEqual(clock.session, .active(minutesLeft: 30))
        XCTAssertEqual(setup.signInManager.signedOut.count, 0)
    }
}
