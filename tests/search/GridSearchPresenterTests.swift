import CoreNavigation
import CorePresenter
import FeatureMainApi
import FeatureShellFakes
import SdkApi
import SdkSession
import SwiftMultiplatformNavigation
import XCTest

@testable import FeatureSearchImpl

@MainActor
final class GridSearchPresenterTests: XCTestCase {
    private let repository = FakeLibraryRepository()
    private let dune = film("m1", "Dune", year: 2021)

    private func open(clock: FakeWatchClock = FakeWatchClock()) -> PresenterTester<
        GridSearchPresenter
    > {
        let providers = FakeLibraryProviders(repository: repository, clock: clock)
        let signInManager = FakeSignInManager(childGraph(look: .grid))
        return PresenterTester {
            GridSearchPresenter(signInManager: signInManager, libraryProviders: providers)
        }
    }

    func testSearchesOnceTypingPausesAndPlaysInPlaceOfThisScreen() async throws {
        let answer = [dune]
        repository.searchAnswer = { _ in .content(answer) }
        let screen = open()
        XCTAssertEqual(screen.current.message, "Type a name: a film, a show, an episode")
        screen.send(.queryChanged("du"))
        try await Task.sleep(for: .milliseconds(100))
        screen.send(.queryChanged("dun"))
        let state = try await screen.state { $0.results != nil }
        XCTAssertEqual(repository.searches, ["dun"])
        XCTAssertNil(state.message)
        XCTAssertEqual(state.results?.map(\.id), ["m1"])
        screen.send(.play("m1"))
        screen.send(.play("m1"))
        XCTAssertEqual(
            screen.navigator.calls,
            [.back, .push(AnyNavKey(TitlePlayer(itemId: "m1", startMs: 0)))],
        )
    }

    func testNothingCalledThatAndAFailureSaySo() async throws {
        repository.searchAnswer = { words in words == "zz" ? .content([]) : .error(.timeout()) }
        let screen = open()
        screen.send(.queryChanged("zz"))
        try await screen.state { $0.message == "Nothing called that" }
        screen.send(.queryChanged("yy"))
        try await screen.state { $0.message == "Couldn't search: \(ApiError.timeout().message)" }
    }

    func testDeletingBackToOneLetterStopsTheSearch() async throws {
        let screen = open()
        screen.send(.queryChanged("du"))
        try await Task.sleep(for: .milliseconds(100))
        screen.send(.queryChanged("d"))
        try await Task.sleep(for: .milliseconds(600))
        XCTAssertEqual(repository.searches, [])
        XCTAssertNil(screen.current.results)
    }

    func testWhatNoLongerFitsSaysSoAndDoesntPlay() async throws {
        let answer = [dune]
        repository.searchAnswer = { _ in .content(answer) }
        // Found with time enough; then it ran down.
        let clock = FakeWatchClock(left: .seconds(100 * 60))
        let screen = open(clock: clock)
        screen.send(.queryChanged("dune"))
        try await screen.state { $0.results != nil }
        clock.left = .seconds(5 * 60)
        screen.send(.play("m1"))
        try await screen.state { $0.notice == "Not enough time left for this one" }
        XCTAssertEqual(screen.navigator.calls, [])
    }

    func testBackGoesBack() async throws {
        let screen = open()
        screen.send(.backClicked)
        XCTAssertEqual(screen.navigator.calls, [.back])
    }

    func testAShowIsItsEpisodesOnlyTheFirstShowsAreOpenedAndOnlyWhatFitsIsKept() async throws {
        let shows = (1...8).map { film("s\($0)", "Show \($0)", type: .series, minutes: nil) }
        let found =
            shows + [
                dune, film("long", "Long", minutes: 300), film("unknown", "Unknown", minutes: nil),
                dune,
            ]
        repository.searchAnswer = { _ in .content(found) }
        for number in 1...8 {
            repository.episodesOf["s\(number)"] = [
                film("e\(number)", "Pilot", type: .episode, minutes: 22)
            ]
        }
        let search = SearchPlayableTitles(
            library: repository,
            clock: FakeWatchClock(left: .seconds(100 * 60)),
        )
        guard case .content(let items) = await search("show") else { return XCTFail("no answer") }
        XCTAssertEqual(Set(repository.episodeAsks), ["s1", "s2", "s3", "s4", "s5"])
        XCTAssertEqual(items.map(\.id), ["e1", "e2", "e3", "e4", "e5", "m1"])
    }
}
