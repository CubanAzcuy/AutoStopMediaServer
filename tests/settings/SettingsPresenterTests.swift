import CoreNavigation
import CoreUILogic
import FeatureAccountsApi
import FeatureSettingsApi
import FeatureSettingsImpl
import FeatureShellFakes
import SdkSession
import SwiftMultiplatformNavigation
import XCTest

@MainActor
final class SettingsPresenterTests: XCTestCase {
    private let trakt = FakeTrakt()
    private let commonSense = FakeCommonSense()
    private let display = FakeDisplaySettingsStore()

    private var everything: FakeConnections {
        FakeConnections(
            trakt: trakt,
            commonSense: commonSense,
            parentalControls: ParentalKey(),
            commonSenseLibrary: CommonSenseKey(),
            componentGallery: GalleryKey(),
        )
    }

    private func make(
        _ graph: SessionGraph?,
        _ connections: (any SettingsConnections)? = nil,
        signIn: FakeSignInManager? = nil,
    ) -> PresenterTester<SettingsPresenter> {
        let signInManager = signIn ?? FakeSignInManager(graph)
        let connections = connections ?? everything
        let display = display
        return PresenterTester {
            SettingsPresenter(
                signInManager: signInManager,
                displaySettings: display,
                settingsConnections: connections,
            )
        }
    }

    private func detail(_ action: SettingsAction, _ state: SettingsState) -> String? {
        state.rows.first { $0.action == action }?.detail
    }

    func testTheOwnerSeesEveryRowInOrder() async throws {
        let tester = make(ownerGraph())
        let state = try await tester.state { $0.rows.count == 7 }
        XCTAssertEqual(
            state.rows.map(\.action),
            [
                .accounts, .parental, .commonSense, .trakt, .loadingBoard, .components,
                .attributions,
            ],
        )
        XCTAssertEqual(
            state.rows.map(\.label),
            [
                "Switch account", "Parental controls", "Common Sense", "Trakt", "Loading board",
                "Component tests", "Attributions",
            ],
        )
    }

    func testASubAccountSeesNoneOfTheOwnersRows() async throws {
        let tester = make(childGraph(look: .full))
        try await tester.settle()
        XCTAssertEqual(
            tester.current.rows.map(\.action),
            [.accounts, .loadingBoard, .components, .attributions],
        )
        XCTAssertTrue(trakt.calls.isEmpty)
    }

    func testSignedOutThereIsOnlyWhatNeedsNoAccount() async throws {
        let tester = make(nil)
        try await tester.settle()
        XCTAssertEqual(tester.current.rows.map(\.action), [.components, .attributions])
    }

    func testRowsTheAppGivesNothingForAreLeftOut() async throws {
        let tester = make(ownerGraph(), NoConnections())
        try await tester.settle()
        XCTAssertEqual(
            tester.current.rows.map(\.action),
            [.accounts, .loadingBoard, .attributions],
        )
    }

    func testSigningInChangesTheRows() async throws {
        let signIn = FakeSignInManager(nil)
        let tester = make(nil, signIn: signIn)
        try await tester.settle()
        signIn.graph.value = ownerGraph()
        try await tester.state { $0.rows.count == 7 }
    }

    func testRowsOpenTheirScreens() async throws {
        let tester = make(ownerGraph())
        try await tester.state { $0.rows.count == 7 }
        for action in [
            SettingsAction.accounts, .parental, .commonSense, .components, .attributions,
        ] {
            tester.send(.settingPicked(action))
        }
        tester.send(.backPressed)
        XCTAssertEqual(
            tester.navigator.calls,
            [
                .push(AnyNavKey(Accounts())), .push(AnyNavKey(ParentalKey())),
                .push(AnyNavKey(CommonSenseKey())), .push(AnyNavKey(GalleryKey())),
                .push(AnyNavKey(Attributions())), .back,
            ],
        )
    }

    func testTheLoadingBoardSwitchesBetweenFlipAndLed() async throws {
        let tester = make(ownerGraph())
        try await tester.state { self.detail(.loadingBoard, $0) == "Flip: split-flap tiles" }
        tester.send(.settingPicked(.loadingBoard))
        try await tester.state { self.detail(.loadingBoard, $0) == "LED: dot-matrix lights" }
        XCTAssertEqual(display.code.value, BoardStyle.led.code)
        tester.send(.settingPicked(.loadingBoard))
        try await tester.state { self.detail(.loadingBoard, $0) == "Flip: split-flap tiles" }
        XCTAssertEqual(display.code.value, BoardStyle.flap.code)
    }

    func testTheCommonSenseRowSaysHowFarTheSyncHasGot() async throws {
        let tester = make(ownerGraph())
        try await tester.state {
            self.detail(.commonSense, $0)
                == "Age ratings for your movies and shows: sync, and fix any by hand"
        }
        let said: [(CommonSenseProgress, String)] = [
            (.running(rated: 0, total: 0), "Getting your library ready…"),
            (.running(rated: 2, total: 9), "Rating in the background: 2 of 9 rated so far"),
            (.done(rated: 0, total: 0), "Up to date: every title has been looked up"),
            (.done(rated: 7, total: 9), "Done: 7 of 9 rated (the rest aren't on Common Sense)"),
            (.failed(reason: "no network"), "Stopped: no network. Open it to try again"),
        ]
        for (progress, words) in said {
            commonSense.progress.value = progress
            try await tester.state { self.detail(.commonSense, $0) == words }
        }
    }

    func testLinkingTraktShowsTheCodeAndCanBeCancelledOrTriedAgain() async throws {
        let tester = make(ownerGraph())
        try await tester.state {
            self.detail(.trakt, $0) == "Track what's watched: OK links a Trakt account"
        }
        tester.send(.settingPicked(.trakt))
        XCTAssertEqual(trakt.calls, ["start u1"])
        trakt.link.value = .starting
        try await tester.state { $0.traktPanel?.message == "Asking Trakt for a code…" }
        trakt.link.value = .waiting(userCode: "ABCD1234", url: "https://trakt.example/activate")
        let waiting = try await tester.state { $0.traktPanel?.code == "ABCD1234" }
        XCTAssertEqual(
            waiting.traktPanel?.message,
            "On your phone, go to trakt.example/activate (or scan the code) and enter:",
        )
        XCTAssertEqual(waiting.traktPanel?.url, "https://trakt.example/activate")
        XCTAssertEqual(detail(.trakt, waiting), "Linking…")
        // OK again while linking does nothing.
        tester.send(.settingPicked(.trakt))
        tester.send(.traktPanelAnswered(retry: false))
        XCTAssertEqual(trakt.calls, ["start u1", "cancel u1"])
        trakt.link.value = .failed(message: "no answer")
        try await tester.state { $0.traktPanel?.failed == true }
        tester.send(.traktPanelAnswered(retry: true))
        XCTAssertEqual(trakt.calls, ["start u1", "cancel u1", "start u1"])
    }

    func testUnlinkingTraktAsksFirst() async throws {
        let tester = make(ownerGraph())
        trakt.link.value = .linked(username: "viewer")
        try await tester.state { self.detail(.trakt, $0) == "Linked as viewer: OK unlinks" }
        tester.send(.settingPicked(.trakt))
        let asked = try await tester.state { $0.unlinkConfirm != nil }
        XCTAssertEqual(asked.unlinkConfirm?.title, "Unlink Trakt?")
        XCTAssertNil(asked.traktPanel)
        tester.send(.unlinkAnswered(unlink: false))
        try await tester.state { $0.unlinkConfirm == nil }
        XCTAssertTrue(trakt.calls.isEmpty)
        tester.send(.settingPicked(.trakt))
        try await tester.state { $0.unlinkConfirm != nil }
        tester.send(.unlinkAnswered(unlink: true))
        try await tester.state { $0.unlinkConfirm == nil }
        for _ in 0..<100 where trakt.calls.isEmpty { try await tester.settle() }
        XCTAssertEqual(trakt.calls, ["unlink u1"])
    }

    func testABuildWithoutATraktKeySaysSoAndDoesNothing() async throws {
        let tester = make(ownerGraph())
        trakt.link.value = .unavailable
        try await tester.state {
            self.detail(.trakt, $0) == "Not set up in this build (needs trakt.clientId)"
        }
        tester.send(.settingPicked(.trakt))
        XCTAssertTrue(trakt.calls.isEmpty)
        XCTAssertNil(tester.current.unlinkConfirm)
    }
}
