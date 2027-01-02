import CoreNavigation
import FeatureAccountsApi
import FeatureHomeApi
import FeatureLibraryApi
import FeatureMainApi
import FeatureSearchApi
import FeatureSettingsApi
import FeatureShellFakes
import SdkApi
import SdkSession
import SwiftMultiplatformNavigation
import XCTest

@testable import FeatureMainImpl

private let leftNotice = "Sam left. Their time ended: pick a time again to come back."

@MainActor
final class MainPresenterTests: XCTestCase {
    private let clock = FakeWatchClock(left: .seconds(20 * 60))
    private let accounts = RecordingNavigator.Call.goTo([AnyNavKey(Accounts())])
    private let home = RecordingNavigator.Call.goTo([AnyNavKey(Home())])

    private func open(_ signInManager: FakeSignInManager, tab: MainTab = .home) -> PresenterTester<
        MainPresenter
    > {
        let providers = FakeLibraryProviders(clock: clock)
        return PresenterTester {
            MainPresenter(
                key: Main(tab: tab),
                signInManager: signInManager,
                libraryProviders: providers,
            )
        }
    }

    func testTheOwnerHasTheTabsAndTheirAccount() async throws {
        let screen = open(FakeSignInManager(ownerGraph()))
        try await screen.settle(until: { screen.current.account != nil })
        let state = screen.current
        XCTAssertEqual(state.tabs, [.home, .movies, .shows, .search])
        XCTAssertEqual(state.selected, .home)
        XCTAssertFalse(state.homeOnly)
        XCTAssertEqual(
            state.account,
            MainAccount(
                id: "u1",
                name: "First",
                serverName: "Den",
                kind: .jellyfin,
                pictureUrl: "http://den.media.example/u1.jpg",
            ),
        )
        XCTAssertNotNil(state.session)
        XCTAssertNil(state.accountMenu)
        XCTAssertNil(state.leaveConfirm)
        XCTAssertFalse(state.signingOut)
        XCTAssertEqual(screen.navigator.calls, [])
    }

    func testTheStateSaysWhoseServerItIs_forItsColours() async throws {
        let signInManager = FakeSignInManager(ownerGraph())
        let screen = open(signInManager)
        XCTAssertEqual(screen.current.serverKind, .jellyfin)
        signInManager.graph.value = ownerGraph(kind: .plex)
        try await screen.state { $0.serverKind == .plex }
        signInManager.graph.value = nil
        try await screen.state { $0.serverKind == nil }
    }

    func testTheFirstFrameAlreadyHasTheTabItOpenedOn() {
        XCTAssertEqual(
            open(FakeSignInManager(ownerGraph()), tab: .movies).current.selected,
            .movies,
        )
    }

    func testPickingATabOpensIt_andTheStackSaysWhichShows() async throws {
        let screen = open(FakeSignInManager(ownerGraph()))
        try await screen.settle(until: { screen.current.account != nil })
        screen.send(.tabSelected(.home))
        XCTAssertEqual(screen.navigator.calls, [])
        screen.send(.tabSelected(.shows))
        XCTAssertEqual(screen.navigator.calls, [.goTo([AnyNavKey(Shows())])])
        screen.send(.tabShown(.shows))
        try await screen.state { $0.selected == .shows }
    }

    func testOpeningSearchShowsItAndClosingGoesBackToTheTabBefore() async throws {
        let screen = open(FakeSignInManager(ownerGraph()))
        try await screen.settle(until: { screen.current.account != nil })
        screen.send(.tabShown(.shows))
        try await screen.state { $0.selected == .shows }
        screen.send(.searchActiveChanged(true))
        XCTAssertEqual(screen.navigator.calls, [.goTo([AnyNavKey(Search())])])
        screen.send(.tabShown(.search))
        try await screen.state { $0.selected == .search }
        screen.send(.searchActiveChanged(false))
        XCTAssertEqual(screen.navigator.calls.last, .goTo([AnyNavKey(Shows())]))
    }

    func testWhatIsTypedInTheTrayReachesTheSessionsQuery() async throws {
        let graph = ownerGraph()
        let screen = open(FakeSignInManager(graph))
        try await screen.settle(until: { screen.current.account != nil })
        screen.send(.searchChanged("du", submitted: false))
        screen.send(.searchChanged("dune", submitted: true))
        XCTAssertEqual(graph.searchQuery.text.value, "dune")
        XCTAssertEqual(
            graph.searchQuery.submitted.value,
            SearchSubmission(text: "dune", spoken: false, number: 1),
        )
    }

    func testTheAccountMenuOpensAndCloses() async throws {
        let screen = open(FakeSignInManager(ownerGraph()))
        screen.send(.accountClicked)
        try await screen.state { $0.accountMenu == [.settings, .switchAccount, .signOut] }
        XCTAssertEqual(
            screen.current.accountMenu?.map(\.label),
            ["Settings", "Switch account", "Sign out"],
        )
        screen.send(.menuDismissed)
        try await screen.state { $0.accountMenu == nil }
    }

    func testSettings_opensOnTop_andClosesTheMenu() async throws {
        let screen = open(FakeSignInManager(ownerGraph()))
        screen.send(.accountClicked)
        screen.send(.settingsClicked)
        try await screen.state { $0.accountMenu == nil }
        XCTAssertEqual(screen.navigator.calls, [.push(AnyNavKey(Settings()))])
    }

    func testSwitchAccount_opensTheAccountsOnTop() async throws {
        let signInManager = FakeSignInManager(ownerGraph())
        let screen = open(signInManager)
        screen.send(.accountClicked)
        screen.send(.switchAccountClicked)
        try await screen.state { $0.accountMenu == nil }
        XCTAssertEqual(screen.navigator.calls, [.push(AnyNavKey(Accounts()))])
        XCTAssertEqual(signInManager.signOuts, 0)
    }

    func testSignOut_endsTheSession_andGoesToTheAccounts() async throws {
        let signInManager = FakeSignInManager(ownerGraph())
        let screen = open(signInManager)
        try await screen.settle(until: { screen.current.account != nil })
        screen.send(.signOutClicked)
        try await screen.settle(until: {
            signInManager.signOuts == 1 && screen.navigator.calls == [accounts]
                && !screen.current.signingOut
        })
        XCTAssertEqual(signInManager.signOuts, 1)
        XCTAssertEqual(screen.navigator.calls, [accounts])
        XCTAssertFalse(screen.current.signingOut)
    }

    func testBackFromTheTop_goesToTheAccounts() async throws {
        let screen = open(FakeSignInManager(ownerGraph()))
        screen.send(.left)
        XCTAssertEqual(screen.navigator.calls, [accounts])
    }

    func testASessionThatEndsByItself_goesToTheAccounts() async throws {
        let signInManager = FakeSignInManager(ownerGraph())
        let screen = open(signInManager)
        try await screen.settle(until: { screen.current.account != nil })
        signInManager.graph.value = nil
        try await screen.settle(until: {
            screen.navigator.calls == [accounts] && screen.current.account == nil
                && screen.current.session == nil
        })
        XCTAssertEqual(screen.navigator.calls, [accounts])
        XCTAssertNil(screen.current.account)
        XCTAssertNil(screen.current.session)
    }

    func testARestoredScreen_resumesTheLastSession() async throws {
        let signInManager = FakeSignInManager()
        signInManager.resumable = ownerGraph()
        let screen = open(signInManager)
        try await screen.state { $0.account?.name == "First" }
        XCTAssertEqual(screen.navigator.calls, [])
    }

    func testAnotherSignIn_startsOnHome_withTheMenuClosed() async throws {
        let signInManager = FakeSignInManager(ownerGraph())
        let screen = open(signInManager)
        try await screen.settle(until: { screen.current.account != nil })
        screen.send(.tabShown(.movies))
        screen.send(.accountClicked)
        let before = screen.current.session
        signInManager.graph.value = ownerGraph()
        let state = try await screen.state {
            $0.session != before && $0.accountMenu == nil && $0.selected == .home
        }
        XCTAssertEqual(state.account?.name, "First")
        XCTAssertEqual(screen.navigator.calls, [home])
    }

    func testASubAccountWithTheSimpleLook_hasHomeOnly() async throws {
        let screen = open(FakeSignInManager(childGraph()), tab: .movies)
        try await screen.settle(until: {
            screen.current.homeOnly && screen.navigator.calls == [home]
        })
        XCTAssertTrue(screen.current.homeOnly)
        XCTAssertEqual(screen.current.tabs, [])
        XCTAssertEqual(screen.current.selected, .home)
        XCTAssertEqual(screen.navigator.calls, [home])
        screen.send(.tabSelected(.shows))
        XCTAssertEqual(screen.navigator.calls, [home])
        screen.send(.accountClicked)
        try await screen.state { $0.accountMenu == [.switchAccount] }
        screen.send(.switchAccountClicked)
        XCTAssertEqual(screen.navigator.calls, [home, accounts])
    }

    func testASubAccountWithTheFullLook_hasTheTabs() async throws {
        let screen = open(FakeSignInManager(childGraph(look: .full)))
        try await screen.settle(until: { screen.current.account != nil })
        XCTAssertFalse(screen.current.homeOnly)
        XCTAssertEqual(screen.current.tabs.count, 4)
        XCTAssertNil(screen.current.account?.pictureUrl)
    }

    func testATimedAccountIsAskedBeforeLeaving_andLeavingEndsItsTime() async throws {
        let screen = open(FakeSignInManager(childGraph(look: .grid, timed: true)))
        screen.send(.left)
        try await screen.state { $0.leaveConfirm?.title == "Leave Sam?" }
        screen.send(.leaveAnswered(leave: false))
        try await screen.state { $0.leaveConfirm == nil }
        XCTAssertEqual(screen.navigator.calls, [])
        XCTAssertEqual(clock.ended, [])
        screen.send(.switchAccountClicked)
        try await screen.state { $0.leaveConfirm != nil }
        screen.send(.leaveAnswered(leave: true))
        XCTAssertEqual(clock.ended, [leftNotice])
        XCTAssertEqual(screen.navigator.calls, [accounts])
    }

    func testATimedAccountIsAskedBeforeSigningOut() async throws {
        let signInManager = FakeSignInManager(childGraph(look: .full, timed: true))
        let screen = open(signInManager)
        screen.send(.signOutClicked)
        try await screen.state { $0.leaveConfirm != nil }
        XCTAssertEqual(signInManager.signOuts, 0)
        screen.send(.leaveAnswered(leave: true))
        // The watch clock ends the session, saying why.
        XCTAssertEqual(clock.ended, [leftNotice])
        XCTAssertEqual(screen.navigator.calls, [])
    }
}
