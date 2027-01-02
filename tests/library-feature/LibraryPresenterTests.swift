import CoreNavigation
import CoreUILogic
import FeatureLibraryApi
import FeatureMainApi
import FeatureShellFakes
import SdkApi
import SdkSession
import SwiftMultiplatformNavigation
import XCTest

@testable import FeatureLibraryImpl

private let first = MediaItem(id: "1", name: "Arrival", year: 2016, type: .movie, libraryId: nil)
private let second = MediaItem(id: "2", name: "Dune", year: 2021, type: .movie, libraryId: nil)

/// The time type-ahead reads, as the test sets it.
private final class TestUptime: @unchecked Sendable {
    var now: Duration = .zero
}

@MainActor
final class LibraryPresenterTests: XCTestCase {
    private let repository = FakeLibraryRepository()

    private func open(
        _ type: LibraryType = .movies,
        signInManager: FakeSignInManager = FakeSignInManager(ownerGraph()),
        providers: FakeLibraryProviders? = nil,
    ) -> PresenterTester<LibraryPresenter> {
        let providers = providers ?? FakeLibraryProviders(repository: repository)
        return PresenterTester {
            LibraryPresenter(type: type, signInManager: signInManager, libraryProviders: providers)
        }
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
        if case .loading(let message) = screen.current.stage {
            XCTAssertEqual(message.destination, "映画")
        } else {
            XCTFail("not loading")
        }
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
        XCTAssertEqual(
            loaded(state)?.cards.map(\.spine),
            [
                SpineLook(
                    posterUrl: "poster",
                    logoUrl: "logo",
                    color: 0x1E3A8A,
                    category: "Drama/Crime",
                    badges: [.ageRating("R")],
                ),
                SpineLook(),
            ],
        )
    }

    func testASpineAsksForASmallerPictureThanItsCard() {
        var item = first
        item.artwork = Artwork(poster: "http://media.example/Items/1/Images/Primary")
        let card = shelfCardOf(item)
        XCTAssertEqual(
            card.posterUrl,
            "http://media.example/Items/1/Images/Primary?fillWidth=400&fillHeight=600",
        )
        XCTAssertEqual(
            card.spine.posterUrl,
            "http://media.example/Items/1/Images/Primary?fillWidth=160&fillHeight=240",
        )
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
        let batman = MediaItem(
            id: "3",
            name: "The Batman",
            year: 2022,
            type: .movie,
            libraryId: nil,
            sortName: "Batman",
        )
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
        try await screen.settle(until: { ids(screen.current) == ["1"] })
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
        try await waitUntil { repository.asked("all") == 2 }
        XCTAssertEqual(ids(screen.current), ["1"])
        repository.all[.movies] = .content([first, second])
        try await reshow(screen)
        try await screen.settle(until: { ids(screen.current) == ["1", "2"] })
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

    private func films(_ names: [(String, String)]) -> [MediaItem] {
        names.enumerated()
            .map { index, name in
                MediaItem(
                    id: "\(index)",
                    name: name.0,
                    year: 2000,
                    type: .movie,
                    libraryId: nil,
                    sortName: name.1,
                )
            }
    }

    func testFindingShowsWhatMatchesBestFirstAndHidesTheRail() async throws {
        repository.all[.movies] = .content(
            films([
                ("Amélie", "Amélie"), ("The Batman", "Batman"), ("Sully the Bat", "Sully the Bat"),
                ("Combat", "Combat"),
            ])
        )
        let screen = open()
        try await screen.state { loaded($0) != nil }
        screen.send(.findChanged("bat"))
        let found = try await screen.state { ids($0) == ["1", "2", "3"] }
        XCTAssertEqual(found.find, "bat")
        XCTAssertEqual(loaded(found)?.letters, [:])
        screen.send(.findChanged("amelie"))
        try await screen.state { ids($0) == ["0"] }
        screen.send(.findChanged("zz"))
        try await screen.state { ids($0) == [] }
        screen.send(.findChanged(""))
        let all = try await screen.state { ids($0)?.count == 4 }
        XCTAssertEqual(loaded(all)?.letters.count, 27)
    }

    func testTypedLettersJumpAndStartOverAfterAPause() async throws {
        repository.all[.movies] = .content(
            films([
                ("Alien", "Alien"), ("The Batman", "Batman"), ("Brazil", "Brazil"),
                ("Dune", "Dune"),
            ])
        )
        let time = TestUptime()
        let providers = FakeLibraryProviders(repository: repository)
        let signInManager = FakeSignInManager(ownerGraph())
        let screen = PresenterTester {
            LibraryPresenter(
                type: .movies,
                signInManager: signInManager,
                libraryProviders: providers,
                uptime: { time.now },
            )
        }
        try await screen.state { loaded($0) != nil }
        screen.send(.typed("b"))
        try await screen.state { $0.jump == LibraryJump(index: 1, number: 1) }
        time.now = .milliseconds(500)
        screen.send(.typed("r"))
        try await screen.state { $0.jump == LibraryJump(index: 2, number: 2) }
        time.now = .seconds(3)
        screen.send(.typed("d"))
        try await screen.state { $0.jump == LibraryJump(index: 3, number: 3) }
        // Nothing starts with "dx": the list stays where it is.
        screen.send(.typed("x"))
        try await screen.settle()
        XCTAssertEqual(screen.current.jump, LibraryJump(index: 3, number: 3))
    }
}
