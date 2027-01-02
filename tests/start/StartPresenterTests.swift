import CoreNavigation
import FeatureAccountsApi
import FeatureMainApi
import FeatureServerAddApi
import FeatureStartApi
import SwiftMultiplatformNavigation
import XCTest

@testable import FeatureStartImpl

/// Fast enough for tests, slow enough that states can be seen.
private let quick = BootTiming(
    perCharacter: .milliseconds(1),
    linePause: .milliseconds(20),
    endPause: .milliseconds(30),
)

@MainActor
final class StartPresenterTests: XCTestCase {
    private func open(_ check: HeldCheck, timing: BootTiming = quick) -> PresenterTester<
        StartPresenter
    > {
        PresenterTester { StartPresenter(startupCheck: check, timing: timing) }
    }

    func testAFastCheck_waitsForTheAnimation() async throws {
        let screen = open(HeldCheck(.home))
        let before = try await screen.state { !$0.lines.isEmpty && $0.done == 1 }
        XCTAssertNil(before.destination)
        let end = try await screen.state { $0.destination != nil }
        XCTAssertEqual(end.destination, .home)
        XCTAssertEqual(end.done, end.lines.count)
    }

    func testASlowCheck_holdsTheDestinationAfterTheAnimationEnds() async throws {
        let check = HeldCheck()
        let screen = open(check)
        let typedOut = try await screen.state { !$0.lines.isEmpty && $0.done == $0.lines.count }
        XCTAssertNil(typedOut.destination)
        XCTAssertTrue(screen.navigator.calls.isEmpty)
        check.complete(.accounts)
        try await screen.state { $0.destination == .accounts }
    }

    func testSkip_finishesTheAnimation_butStillWaitsForTheCheck() async throws {
        let check = HeldCheck()
        let screen = open(check, timing: BootTiming())
        try await screen.settle(until: { !screen.current.lines.isEmpty })
        screen.send(.skip)
        let skipped = try await screen.state { !$0.lines.isEmpty && $0.done == $0.lines.count }
        XCTAssertNil(skipped.destination)
        check.complete(.addServer)
        try await screen.state { $0.destination == .addServer }
    }

    func testEachDestination_replacesTheStack() async throws {
        for (destination, root) in [
            (StartDestination.home, AnyNavKey(Main())), (.accounts, AnyNavKey(Accounts())),
            (.addServer, AnyNavKey(ServerAdd())),
        ] {
            let screen = open(HeldCheck(destination))
            try await screen.state { $0.destination == destination }
            try await screen.settle(until: { !screen.navigator.calls.isEmpty })
            XCTAssertEqual(screen.navigator.calls, [.goTo([root])])
        }
    }

    func testAFailingCheck_fallsBackToAddingAServer() async throws {
        let screen = open(HeldCheck(failing: true))
        try await screen.state { $0.destination == .addServer }
    }

    func testTheAnimation_takesItsTimeline_notLonger() async throws {
        let timing = BootTiming()
        let clock = ContinuousClock()
        let start = clock.now
        let screen = open(HeldCheck(.home), timing: timing)
        let first = try await screen.state { !$0.lines.isEmpty }
        let total = timing.total(first.lines)
        try await screen.state { $0.destination != nil }
        let took = clock.now - start
        XCTAssertGreaterThanOrEqual(took, total)
        XCTAssertLessThan(took, total + .milliseconds(600))
    }

    func testTheBootLog_isSixDifferentLines_thenReady() {
        let lines = BootLines.pick()
        XCTAssertEqual(lines.count, 7)
        XCTAssertEqual(Set(lines.dropLast()).count, 6)
        XCTAssertEqual(lines.last, BootLines.last)
    }
}

final class SavedSessionCheckTests: XCTestCase {
    private let store = FakeServerStore(), signInManager = FakeSignInManager()

    private func destination() async -> StartDestination {
        await SavedSessionCheck(serverStore: store, signInManager: signInManager).destination()
    }

    func testASavedUser_startsTheirSession_andGoesHome() async {
        signInManager.resumes = true
        let destination = await destination()
        XCTAssertEqual(destination, .home)
    }

    func testSavedServersWithoutAUser_goToTheAccounts() async {
        store.has = true
        let destination = await destination()
        XCTAssertEqual(destination, .accounts)
    }

    func testNothingSaved_goesToAddServer() async {
        let destination = await destination()
        XCTAssertEqual(destination, .addServer)
    }

    func testAStorageFailure_goesToAddServer() async {
        store.isBroken = true
        let destination = await destination()
        XCTAssertEqual(destination, .addServer)
    }
}
