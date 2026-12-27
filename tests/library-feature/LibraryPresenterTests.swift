import CoreNavigation
import CoreUILogic
import FeatureLibraryApi
@testable import FeatureLibraryImpl
import FeatureMainApi
import FeatureShellFakes
import SdkApi
import SdkSession
import SwiftMultiplatformNavigation
import XCTest

private let first = MediaItem(id: "1", name: "Arrival", year: 2016, type: .movie, libraryId: nil)
private let second = MediaItem(id: "2", name: "Dune", year: 2021, type: .movie, libraryId: nil)

@MainActor
final class LibraryPresenterTests: XCTestCase {
    private let repository = FakeLibraryRepository()

    private func open(_ type: LibraryType = .movies, signInManager: FakeSignInManager = FakeSignInManager(ownerGraph()),
                      providers: FakeLibraryProviders? = nil) -> PresenterTester<LibraryPresenter> {
        let providers = providers ?? FakeLibraryProviders(repository: repository)
        return PresenterTester { LibraryPresenter(type: type, signInManager: signInManager, libraryProviders: providers) }
    }

    private func loaded(_ state: LibraryState) -> (cards: [ShelfCard], letters: LetterIndex)? {
        if case .loaded(let cards, let letters) = state.stage { (cards, letters) } else { nil }
    }

    private func failure(_ state: LibraryState) -> String? {
        if case .failed(let reason) = state.stage { reason } else { nil }
    }

    private func ids(_ state: LibraryState) -> [String]? { loaded(state)?.cards.map(\.id) }

    private func reshow(_ screen: PresenterTester<LibraryPresenter>) async throws {
        screen.cover()
        try await screen.settle()
        screen.show()
        try await screen.settle()
    }

    func testStartLoadsEverythingInOrder() async throws {
        repository.all[.movies] = .content([first, second])
        let screen = open()
        if case .loading(let message) = screen.current.stage { XCTAssertEqual(message.destination, "映画") } else { XCTFail("not loading") }
        let state = try await screen.state { loaded($0) != nil }
        XCTAssertEqual(ids(state), ["1", "2"])
        XCTAssertEqual(loaded(state)?.cards.map(\.subtitle), ["2016", "2021"])
    }

    func testACardCarriesItsVhsSpine() async throws {
        var painted = first
        painted.genres = ["Drama", "Crime", "Mystery"]
        painted.officialRating = "R"
        painted.artwork = Artwork(poster: "poster", logo: "logo", posterColor: 0x1E3A8A)
        var bare = second
        bare.artwork = Artwork(thumb: "thumb")
        repository.all[.movies] = .content([painted, bare])
        let screen = open()
        let state = try await screen.state { loaded($0) != nil }
        XCTAssertEqual(loaded(state)?.cards.map(\.spine), [
            SpineLook(posterUrl: "poster", logoUrl: "logo", color: 0x1E3A8A, category: "Drama/Crime", badges: [.ageRating("R")]),
            SpineLook(),
        ])
    }

    func testTheShowsTabAsksForShows() async throws {
        repository.all[.shows] = .content([second])
        let screen = open(.shows)
        try await screen.state { ids($0) == ["2"] }
    }

    func testAnEmptyLibrary() async throws {
        repository.all[.movies] = .content([])
        let screen = open()
        let state = try await screen.state { loaded($0) != nil }
        XCTAssertEqual(ids(state), [])
        XCTAssertEqual(loaded(state)?.letters["A"], LetterStart(index: 0, hasItems: false))
    }

    func testLettersJumpToWhereTheyStart() async throws {
        let batman = MediaItem(id: "3", name: "The Batman", year: 2022, type: .movie, libraryId: nil, sortName: "Batman")
        repository.all[.movies] = .content([first, batman, second])
        let screen = open()
        let state = try await screen.state { loaded($0) != nil }
        let letters = try XCTUnwrap(loaded(state)?.letters)
        XCTAssertEqual(letters.count, 27)
        XCTAssertEqual(letters["A"], LetterStart(index: 0, hasItems: true))
        // "The Batman" files under B.
        XCTAssertEqual(letters["B"], LetterStart(index: 1, hasItems: true))
        XCTAssertEqual(letters["C"], LetterStart(index: 2, hasItems: false))
    }

    func testAFailedLoadIsTriedAgainWhenShownAgain() async throws {
        repository.all[.movies] = .error(.timeout())
        let screen = open()
        try await screen.state { failure($0) == ApiError.timeout().message }
        repository.all[.movies] = .content([first])
        try await reshow(screen)
        XCTAssertEqual(ids(screen.current), ["1"])
    }

    func testRetryLoadsAgain() async throws {
        repository.all[.movies] = .error(.timeout())
        let screen = open()
        try await screen.state { failure($0) != nil }
        repository.all[.movies] = .content([first])
        screen.send(.retryClicked)
        try await screen.state { ids($0) == ["1"] }
    }

    func testComingBackKeepsWhatWasLoaded() async throws {
        repository.all[.movies] = .content([first])
        let screen = open()
        try await screen.state { loaded($0) != nil }
        try await reshow(screen)
        XCTAssertEqual(repository.asked("all"), 1)
    }

    func testPlayingSomethingLoadsAgainAndAFailureKeepsTheList() async throws {
        repository.all[.movies] = .content([first])
        let screen = open()
        try await screen.state { loaded($0) != nil }
        repository.all[.movies] = .error(.timeout())
        repository.played = ["1"]
        try await reshow(screen)
        XCTAssertEqual(ids(screen.current), ["1"])
        repository.all[.movies] = .content([first, second])
        try await reshow(screen)
        XCTAssertEqual(ids(screen.current), ["1", "2"])
    }

    func testAClickOpensTheTitle() async throws {
        repository.all[.movies] = .content([first])
        let screen = open()
        try await screen.state { loaded($0) != nil }
        screen.send(.itemClicked("1"))
        XCTAssertEqual(screen.navigator.calls, [.push(AnyNavKey(TitleDetails(itemId: "1")))])
    }

    func testAnotherSessionLoadsItsOwn() async throws {
        repository.all[.movies] = .content([first])
        let providers = FakeLibraryProviders(repository: repository)
        let signInManager = FakeSignInManager(ownerGraph())
        let screen = open(signInManager: signInManager, providers: providers)
        try await screen.state { ids($0) == ["1"] }
        let child = childGraph()
        let others = FakeLibraryRepository()
        others.all[.movies] = .content([second])
        providers.others[ObjectIdentifier(child)] = others
        signInManager.graph.value = child
        try await screen.state { ids($0) == ["2"] }
    }
}
