import CoreNavigation
import FeatureAccountsApi
@testable import FeatureHomeImpl
import SdkApi
import SwiftMultiplatformNavigation
import XCTest

private let films = Library(id: "l1", name: "Films", type: .movies)

@MainActor
final class HomePresenterTests: XCTestCase {
    private let signInManager = FakeSignInManager()
    private let accounts = RecordingNavigator.Call.goTo([AnyNavKey(Accounts())])

    private func open() -> PresenterTester<HomePresenter> {
        PresenterTester { [signInManager] in HomePresenter(signInManager: signInManager) }
    }

    func testItShowsWhoIsSignedIn_andTheLibraries() async throws {
        signInManager.graph.value = session("First", library: FakeLibrary(.content([films])))
        let screen = open()
        let state = try await screen.state { $0.libraries == .loaded([films]) }
        XCTAssertEqual(state.account?.name, "First")
        XCTAssertEqual(state.account?.serverName, "Den")
        XCTAssertEqual(state.account?.kind, .jellyfin)
        XCTAssertTrue(screen.navigator.calls.isEmpty)
    }

    func testAFailure_isShown_andRetryReadsAgain() async throws {
        let library = FakeLibrary(.error(.timeout()), .content([films]))
        signInManager.graph.value = session("First", library: library)
        let screen = open()
        try await screen.state { $0.libraries == .failed("The server took too long to respond") }
        screen.send(.retryClicked)
        try await screen.state { $0.libraries == .loaded([films]) }
        XCTAssertEqual(library.reads, 2)
    }

    func testSwitchAccount_opensTheAccounts() async throws {
        signInManager.graph.value = session("First", library: FakeLibrary(.content([])))
        let screen = open()
        screen.send(.switchAccountClicked)
        XCTAssertEqual(screen.navigator.calls, [.push(AnyNavKey(Accounts()))])
    }

    func testSignOut_endsTheSession_andGoesToTheAccounts() async throws {
        signInManager.graph.value = session("First", library: FakeLibrary(.content([])))
        let screen = open()
        try await screen.settle()
        screen.send(.signOutClicked)
        try await screen.settle()
        XCTAssertEqual(signInManager.signOuts, 1)
        XCTAssertEqual(screen.navigator.calls, [accounts])
    }

    func testASessionThatEndsByItself_goesToTheAccounts() async throws {
        signInManager.graph.value = session("First", library: FakeLibrary(.content([])))
        let screen = open()
        try await screen.settle()
        signInManager.graph.value = nil
        try await screen.settle()
        XCTAssertEqual(screen.navigator.calls, [accounts])
    }

    func testARestoredScreen_resumesTheLastSession() async throws {
        signInManager.resumable = session("First", library: FakeLibrary(.content([films])))
        let screen = open()
        try await screen.state { $0.libraries == .loaded([films]) }
        XCTAssertTrue(screen.navigator.calls.isEmpty)
    }

    func testAnotherSession_readsItsOwnLibraries() async throws {
        signInManager.graph.value = session("First", library: FakeLibrary(.content([films])))
        let screen = open()
        try await screen.state { $0.libraries == .loaded([films]) }
        signInManager.graph.value = session("Second", library: FakeLibrary(.content([])))
        try await screen.state { $0.account?.name == "Second" && $0.libraries == .loaded([]) }
    }
}
