import CoreNavigation
import CoreUILogic
import DataLibraryApi
import FeatureAccountsApi
import FeatureHomeApi
import FeatureMainApi
import FeatureSearchApi
import FeatureShellFakes
import SdkApi
import SdkSession
import SwiftMultiplatformNavigation
import XCTest

@testable import FeatureHomeImpl

private let dune = MediaItem(id: "1", name: "Dune", year: 2021, type: .movie, libraryId: nil)
private let arrival = MediaItem(id: "2", name: "Arrival", year: 2016, type: .movie, libraryId: nil)

private func timedItem(_ id: String, _ type: ItemType, minutes: Int) -> MediaItem {
    MediaItem(
        id: id,
        name: id,
        year: 2020,
        type: type,
        libraryId: nil,
        runtime: .seconds(minutes * 60),
    )
}

@MainActor
final class HomePresenterTests: XCTestCase {
    private let repository = FakeLibraryRepository()

    private func open(
        _ graph: SessionGraph = ownerGraph(),
        clock: FakeWatchClock = FakeWatchClock(),
    ) -> PresenterTester<HomePresenter> {
        let signInManager = FakeSignInManager(graph)
        let providers = FakeLibraryProviders(repository: repository, clock: clock)
        return PresenterTester {
            HomePresenter(signInManager: signInManager, libraryProviders: providers)
        }
    }

    private func pushed(_ keys: any NavKey...) -> [RecordingNavigator.Call] {
        keys.map { .push(AnyNavKey($0)) }
    }

    private func rows(_ state: HomeState) -> (spotlight: [ShelfCard], shelves: [HomeShelf])? {
        if case .rows(let spotlight, let shelves) = state.stage {
            (spotlight, shelves)
        } else {
            nil
        }
    }

    private func grid(_ state: HomeState) -> [ShelfCard]? {
        if case .grid(let cards) = state.stage { cards } else { nil }
    }

    private func failure(_ state: HomeState) -> String? {
        if case .failed(let reason) = state.stage { reason } else { nil }
    }

    func testStartLoadsTheShelvesInOrder() async throws {
        repository.home = .content(shelvesOf((.continueWatching, [dune]), (.latest, [arrival])))
        let screen = open()
        if case .loading(let message) = screen.current.stage {
            XCTAssertEqual(message.accent, .jellyfin)
        } else {
            XCTFail("not loading")
        }
        let state = try await screen.state { rows($0) != nil }
        let page = try XCTUnwrap(rows(state))
        XCTAssertEqual(page.shelves.map(\.key), [.continueWatching, .latest])
        XCTAssertEqual(page.shelves.map(\.title), ["Continue watching", "Recently added"])
        XCTAssertEqual(page.shelves[1].cards.map(\.title), ["Arrival"])
        XCTAssertEqual(page.shelves[1].cards[0].subtitle, "2016")
        // Spotlight: what to continue first, then the newest.
        XCTAssertEqual(page.spotlight.map(\.id), ["1", "2"])
        XCTAssertNil(state.notice)
        XCTAssertNil(state.timeUp)
    }

    func testAMovieOpensItsDetails() async throws {
        repository.home = .content(shelvesOf((.latest, [dune])))
        let screen = open()
        try await screen.state { rows($0) != nil }
        screen.send(.itemClicked("1"))
        XCTAssertEqual(screen.navigator.calls, pushed(TitleDetails(itemId: "1")))
    }

    func testAnEpisodePlaysFromWhereItStopped() async throws {
        let episode = MediaItem(
            id: "e1",
            name: "Pilot",
            year: 2020,
            type: .episode,
            libraryId: nil,
            seasonNumber: 1,
            episodeNumber: 3,
            runtime: .seconds(48 * 60),
            userData: UserData(resumePosition: .seconds(12 * 60)),
        )
        repository.home = .content(shelvesOf((.continueWatching, [episode])))
        let screen = open()
        let state = try await screen.state { rows($0) != nil }
        let card = try XCTUnwrap(rows(state)?.shelves[0].cards[0])
        XCTAssertEqual(card.subtitle, "S1 · E3")
        XCTAssertEqual(card.progress, 0.25)
        screen.send(.itemClicked("e1"))
        XCTAssertEqual(
            screen.navigator.calls,
            pushed(TitlePlayer(itemId: "e1", startMs: 12 * 60_000)),
        )
    }

    func testAnEmptyLibrary_isContentWithNothingInIt() async throws {
        repository.home = .content(Shelves())
        let screen = open()
        let state = try await screen.state { rows($0) != nil }
        XCTAssertEqual(rows(state)?.spotlight, [])
        XCTAssertEqual(rows(state)?.shelves, [])
    }

    func testAFailedLoadIsShown_andRetryLoadsAgain() async throws {
        repository.home = .error(.timeout())
        let screen = open()
        let failed = try await screen.state { failure($0) != nil }
        XCTAssertEqual(failure(failed), ApiError.timeout().message)
        repository.home = .content(shelvesOf((.latest, [dune])))
        screen.send(.retryClicked)
        try await screen.state { rows($0) != nil }
        XCTAssertEqual(repository.asked("home"), 2)
    }

    func testTheUsualAccountLoadsOnce() async throws {
        repository.home = .content(shelvesOf((.latest, [dune])))
        let screen = open()
        try await screen.state { rows($0) != nil }
        screen.cover()
        try await screen.settle()
        screen.show()
        try await screen.settle()
        XCTAssertEqual(repository.asked("home"), 1)
    }

    func testTheSimpleLookHasItsOwnRows_andOpensEverythingsOverview() async throws {
        let episodes = (1...20).map { timedItem("e\($0)", .episode, minutes: 20) }
        let movies = (1...20).map { timedItem("m\($0)", .movie, minutes: 90) }
        repository.home = .content(
            shelvesOf((.continueWatching, [dune, arrival]), (.latest, [dune]))
        )
        repository.episodesAnswer = .content(episodes)
        repository.randomMovies = .content(movies)
        let screen = open(childGraph(look: .simple))
        let state = try await screen.state { rows($0) != nil }
        let page = try XCTUnwrap(rows(state))
        XCTAssertEqual(page.shelves.map(\.key), [.continueWatching, .tv, .movies])
        XCTAssertEqual(page.shelves.map { $0.cards.count }, [1, 12, 12])
        XCTAssertEqual(page.spotlight.count, 4)
        screen.send(.itemClicked("e1"))
        XCTAssertEqual(screen.navigator.calls, pushed(TitleDetails(itemId: "e1")))
    }

    func testTheGridLookPlaysOnOkAndOnlyShowsWhatFits() async throws {
        repository.randomMovies = .content(
            (1...20).map { timedItem("m\($0)", .movie, minutes: 40 + $0) }
        )
        repository.episodesAnswer = .content(
            (1...20).map { timedItem("e\($0)", .episode, minutes: 22) }
        )
        let clock = FakeWatchClock(left: .seconds(50 * 60))
        let screen = open(childGraph(look: .grid, timed: true), clock: clock)
        let state = try await screen.state { grid($0) != nil }
        let tiles = try XCTUnwrap(grid(state))
        XCTAssertEqual(tiles.count, 25)
        XCTAssertTrue(tiles.allSatisfy(\.available))
        XCTAssertEqual(tiles[0].length, "22m")
        screen.send(.itemClicked(tiles[0].id))
        XCTAssertEqual(
            screen.navigator.calls,
            pushed(TitlePlayer(itemId: tiles[0].id, startMs: 0)),
        )
        XCTAssertEqual(clock.ended, [])
    }

    func testATitleThatDoesntFitSaysSoAndDoesntPlay() async throws {
        repository.randomMovies = .content([timedItem("short", .movie, minutes: 20)])
        repository.home = .content(Shelves())
        let long = timedItem("long", .movie, minutes: 120)
        let unknown = MediaItem(
            id: "unknown",
            name: "unknown",
            year: nil,
            type: .movie,
            libraryId: nil,
        )
        let clock = FakeWatchClock(left: .seconds(30 * 60))
        // A full-look timed account: the usual rows, which can hold what doesn't fit; only playing
        // asks.
        repository.home = .content(
            shelvesOf(
                (.continueWatching, [timedItem("e-long", .episode, minutes: 120)]),
                (.latest, [long, unknown]),
            )
        )
        let screen = open(childGraph(look: .full, timed: true), clock: clock)
        try await screen.state { rows($0) != nil }
        screen.send(.itemClicked("e-long"))
        try await screen.state { $0.notice == "Not enough time left for this one" }
        XCTAssertEqual(screen.navigator.calls, [])
        screen.send(.noticeClosed)
        try await screen.state { $0.notice == nil }
    }

    func testASecondClickDoesntOpenASecondPlayer_untilHomeIsBack() async throws {
        repository.home = .content(
            shelvesOf((.continueWatching, [timedItem("e1", .episode, minutes: 20)]))
        )
        let screen = open()
        try await screen.state { rows($0) != nil }
        screen.send(.itemClicked("e1"))
        screen.send(.itemClicked("e1"))
        XCTAssertEqual(screen.navigator.calls.count, 1)
        screen.cover()
        try await screen.settle()
        screen.show()
        try await screen.settle()
        // The screen takes clicks again only after it was composed: on a busy machine the first can
        // come too soon.
        for _ in 0..<50 where screen.navigator.calls.count < 2 {
            screen.send(.itemClicked("e1"))
            try await screen.settle()
        }
        XCTAssertEqual(screen.navigator.calls.count, 2)
    }

    func testAFailedGridLoadIsAnErrorNotTheEndOfTheSession() async throws {
        let unreachable = ApiError.unreachable(address: "http://den")
        repository.randomMovies = .error(unreachable)
        repository.episodesAnswer = .error(unreachable)
        let clock = FakeWatchClock(left: .seconds(30 * 60))
        let screen = open(childGraph(look: .grid, timed: true), clock: clock)
        let state = try await screen.state { failure($0) != nil }
        XCTAssertEqual(failure(state), unreachable.message)
        XCTAssertEqual(clock.foundNothing, 0)
    }

    func testTheGridReloadsWhenShownAgain_andAFailureKeepsIt() async throws {
        repository.randomMovies = .content([
            timedItem("m1", .movie, minutes: 20), timedItem("m2", .movie, minutes: 25),
        ])
        let screen = open(childGraph(look: .grid))
        try await screen.state { grid($0)?.count == 2 }
        repository.played = ["m1"]
        repository.randomMovies = .error(.timeout())
        screen.cover()
        try await screen.settle()
        screen.show()
        try await screen.settle(until: { repository.asked("random movies") == 2 })
        XCTAssertEqual(grid(screen.current)?.count, 2)
        repository.randomMovies = .content([timedItem("m3", .movie, minutes: 30)])
        screen.cover()
        try await screen.settle()
        screen.show()
        try await screen.state { grid($0)?.map(\.id) == ["m2", "m3"] }
    }

    func testNothingShortEnough_isTimeUp_andOkEndsTheSession() async throws {
        let clock = FakeWatchClock(left: .seconds(5 * 60))
        repository.randomMovies = .content([timedItem("m1", .movie, minutes: 90)])
        let screen = open(childGraph(look: .grid, timed: true), clock: clock)
        let state = try await screen.state { $0.timeUp != nil }
        XCTAssertEqual(state.timeUp, "Nothing is short enough to fit in the time left.")
        XCTAssertEqual(clock.foundNothing, 1)
        screen.send(.timeUpOk)
        XCTAssertEqual(
            clock.ended,
            ["Time's up. Nothing is short enough to fit in the time left."],
        )
        XCTAssertEqual(screen.navigator.calls, [.goTo([AnyNavKey(Accounts())])])
    }

    func testTheGridsSearchButtonOpensItsSearch() async throws {
        let screen = open(childGraph(look: .grid))
        screen.send(.searchClicked)
        XCTAssertEqual(screen.navigator.calls, [.push(AnyNavKey(GridSearch()))])
    }
}
