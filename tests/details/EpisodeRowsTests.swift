import CoreUILogic
import XCTest

@testable import FeatureDetailsImpl

/// The episodes a show's page lists, as the terminal's list of episodes reads them.
final class EpisodeRowsTests: XCTestCase {
    private let stills = [
        StillCardItem(id: "e1", title: "The Key", subtitle: "S1 · E1"),
        StillCardItem(id: "e2", title: "The Door", subtitle: "S1 · E2"),
        StillCardItem(id: "e3", title: "Keys Again"),
    ]

    private func show() -> MovieDetailsState {
        var state = MovieDetailsState()
        state.shelves = [
            DetailsShelfRow(shelf: .castAndCrew, content: .people([])),
            DetailsShelfRow(shelf: .episodes, content: .stills(stills)),
        ]
        return state
    }

    func testAShowsEpisodesKeepTheirPlaceOnThePage() {
        XCTAssertEqual(
            episodesOf(show()),
            [
                EpisodeRow(place: 0, still: stills[0]), EpisodeRow(place: 1, still: stills[1]),
                EpisodeRow(place: 2, still: stills[2]),
            ],
        )
    }

    func testAFilmAndAPageThatIsLoadingHaveNone() {
        var film = MovieDetailsState()
        film.shelves = [DetailsShelfRow(shelf: .extras, content: .stills(stills))]
        XCTAssertEqual(episodesOf(film), [])
        XCTAssertEqual(episodesOf(MovieDetailsState()), [])
    }

    func testFindingIsByTitleOrNumbersInAnyCaseAndKeepsThePlace() {
        let all = episodesOf(show())
        XCTAssertEqual(episodes(all, matching: ""), all)
        XCTAssertEqual(episodes(all, matching: "KEY").map(\.place), [0, 2])
        XCTAssertEqual(episodes(all, matching: "e2").map(\.still.id), ["e2"])
        XCTAssertEqual(episodes(all, matching: "window"), [])
    }
}
