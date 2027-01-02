import CoreAiApi
import CoreNavigation
import CorePresenter
import CoreUILogic
import FeatureMainApi
import FeatureShellFakes
import SdkApi
import SdkSession
import SwiftMultiplatformNavigation
import XCTest

@testable import FeatureSearchImpl

private let spoken = "matt damon grows potatoes on mars"

@MainActor
final class SearchPresenterTests: XCTestCase {
    private let repository = FakeLibraryRepository()
    private let remake = film("1", "The Martian", year: 1998)
    private let martian = film("2", "The Martian", year: 2015)

    private func finds(_ items: [MediaItem]) { repository.searchAnswer = { _ in .content(items) } }

    private func open(
        _ model: FakeLanguageModel = FakeLanguageModel(),
        graph: SessionGraph = ownerGraph(),
        clock: FakeWatchClock = FakeWatchClock(),
    ) -> PresenterTester<SearchPresenter> {
        let providers = FakeLibraryProviders(repository: repository, clock: clock)
        let signInManager = FakeSignInManager(graph)
        return PresenterTester {
            SearchPresenter(
                signInManager: signInManager,
                libraryProviders: providers,
                languageModel: model,
            )
        }
    }

    func testTypingSearchesOnceItPauses() async throws {
        finds([martian])
        let screen = open()
        screen.send(.queryChanged("ma", submitted: false))
        try await Task.sleep(for: .milliseconds(100))
        screen.send(.queryChanged("mar", submitted: false))
        let state = try await screen.state { $0.results != nil }
        XCTAssertEqual(repository.searches, ["mar"])
        XCTAssertEqual(state.results?.heading, "Results for mar")
        XCTAssertEqual(state.results?.cards.map(\.id), ["2"])
        XCTAssertNil(state.results?.guesses)
        XCTAssertNil(state.working)
    }

    func testThePressedSearchShowsWhatItsDoingThenTheResults() async throws {
        let gate = StateHolder(false)
        let answer = [martian]
        repository.searchAnswer = { _ in
            for await open in gate.values where open { break }
            return .content(answer)
        }
        let screen = open()
        screen.send(.queryChanged("the martian", submitted: true))
        try await screen.state { $0.working == "Searching for “the martian”…" }
        gate.value = true
        let state = try await screen.state { $0.results != nil }
        XCTAssertNil(state.working)
        XCTAssertEqual(state.results?.heading, "Results for the martian")
    }

    func testADescriptionIsTurnedIntoATitleFirst() async throws {
        finds([remake, martian])
        let model = FakeLanguageModel(reply: "1. **The Martian (2015)**\n2. Red Planet (2000)")
        let screen = open(model)
        screen.send(.queryChanged(spoken, submitted: false))
        try await screen.state { $0.askModel == "Ask AI what this is" }
        screen.send(.askModelClicked)
        let state = try await screen.state { $0.results?.heading == "Best matches" }
        XCTAssertTrue(
            model.instructions.single?.hasSuffix("Description: \(spoken)\nAnswer:\n") == true
        )
        XCTAssertEqual(
            Set(repository.searches.filter { $0 != spoken }),
            ["The Martian", "Red Planet"],
        )
        XCTAssertEqual(state.results?.heard, "You asked: “\(spoken)”")
        XCTAssertEqual(
            state.results?.guesses,
            "Looked for: The Martian (2015) · Red Planet (2000)",
        )
        // The first guess's year comes first, each title once.
        XCTAssertEqual(state.results?.cards.map(\.id), ["2", "1"])
        XCTAssertNil(state.askModel)
        // The pause after typing doesn't search the description as a title afterwards.
        try await Task.sleep(for: .milliseconds(500))
        XCTAssertEqual(screen.current.results?.heading, "Best matches")
    }

    func testAThinkingModelSaysSo() async throws {
        finds([martian])
        let model = FakeLanguageModel(reply: "The Martian (2015)")
        model.hold = true
        let screen = open(model)
        screen.send(.queryChanged(spoken, submitted: false))
        screen.send(.askModelClicked)
        try await screen.state { $0.working == "Working out what you meant…" }
        model.hold = false
        try await screen.state { $0.results?.heading == "Best matches" }
    }

    func testAModelThatFailsOrTimesOutSearchesTheWords() async throws {
        finds([])
        let screen = open(FakeLanguageModel(reply: nil))
        screen.send(.queryChanged(spoken, submitted: false))
        screen.send(.askModelClicked)
        let state = try await screen.state { $0.results?.heard != nil }
        XCTAssertEqual(repository.searches.last, spoken)
        XCTAssertNil(state.results?.guesses)
        XCTAssertEqual(state.results?.nothingFound, "Nothing found for \(spoken)")
    }

    func testWithoutAKeyTheAiIsNotOfferedAndSearchWorks() async throws {
        finds([martian])
        let screen = open(FakeLanguageModel(canAnswer: false))
        screen.send(.queryChanged("martian", submitted: true))
        let state = try await screen.state { $0.results != nil }
        XCTAssertNil(state.askModel)
    }

    func testTheWaitingSearchGoesThroughTheModelOnceItArrives() async throws {
        finds([martian])
        let model = FakeLanguageModel(
            reply: "The Martian (2015)",
            canAnswer: false,
            status: .notDownloaded,
        )
        let screen = open(model)
        screen.send(.queryChanged(spoken, submitted: false))
        screen.send(.askModelClicked)
        try await screen.state { $0.results?.heading == "Results for \(spoken)" }
        XCTAssertEqual(model.downloads, 1)
        model.canAnswer = true
        model.statusHolder.value = .downloaded
        try await screen.state { $0.results?.heading == "Best matches" }
        XCTAssertEqual(repository.searches.last, "The Martian")
    }

    func testAFailedSearchSaysWhy() async throws {
        repository.searchAnswer = { _ in .error(.timeout()) }
        let screen = open()
        screen.send(.queryChanged("dune", submitted: true))
        try await screen.state { $0.error == ApiError.timeout().message }
    }

    func testComingBackDoesntAskTheModelAgain() async throws {
        finds([martian])
        let model = FakeLanguageModel(reply: "The Martian (2015)")
        let screen = open(model)
        screen.send(.queryChanged(spoken, submitted: false))
        screen.send(.askModelClicked)
        try await screen.state { $0.results?.heading == "Best matches" }
        let searches = repository.searches.count
        screen.cover()
        try await screen.settle()
        screen.show()
        try await Task.sleep(for: .milliseconds(600))
        XCTAssertEqual(model.instructions.count, 1)
        XCTAssertEqual(repository.searches.count, searches)
    }

    func testAMovieOrShowOpensItsPageAndAnEpisodePlaysFromWhereItStopped() async throws {
        var episode = film("e", "Pilot", type: .episode)
        episode.userData = UserData(played: false, isFavorite: false, resumePosition: .seconds(61))
        finds([martian, episode])
        let screen = open()
        screen.send(.queryChanged("x", submitted: true))
        try await screen.state { $0.results != nil }
        screen.send(.itemClicked("2"))
        screen.send(.itemClicked("e"))
        screen.send(.itemClicked("e"))
        XCTAssertEqual(
            screen.navigator.calls,
            [
                .push(AnyNavKey(TitleDetails(itemId: "2"))),
                .push(AnyNavKey(TitlePlayer(itemId: "e", startMs: 61000))),
            ],
        )
    }

    func testAnEpisodeTooLongForTheTimeLeftSaysSo() async throws {
        finds([
            film("e", "Pilot", type: .episode, minutes: 90),
            film("u", "Unknown", type: .video, minutes: nil),
        ])
        let screen = open(
            graph: childGraph(timed: true),
            clock: FakeWatchClock(left: .seconds(300)),
        )
        screen.send(.queryChanged("x", submitted: true))
        try await screen.state { $0.results != nil }
        screen.send(.itemClicked("e"))
        try await screen.state { $0.notice == "Not enough time left for this one" }
        screen.send(.noticeClosed)
        screen.send(.itemClicked("u"))
        try await screen.state { $0.notice == "Length unknown: can't play on a timed account" }
        XCTAssertEqual(screen.navigator.calls, [])
    }

    func testTimeUpBlocksThePage() async throws {
        let clock = FakeWatchClock(left: .seconds(300))
        let screen = open(graph: childGraph(timed: true), clock: clock)
        try await screen.settle()
        clock.state.value = .ended(.noTimeLeft)
        try await screen.state { $0.timeUp == "There's no time left to watch." }
        screen.send(.timeUpOk)
        XCTAssertEqual(clock.ended, ["Time's up. There's no time left to watch."])
    }
}

extension Array {
    var single: Element? { count == 1 ? first : nil }
}
