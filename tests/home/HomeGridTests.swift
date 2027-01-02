import SdkApi
import XCTest

@testable import FeatureHomeImpl

private func title(_ id: String, _ type: ItemType, _ minutes: Int) -> MediaItem {
    MediaItem(
        id: id,
        name: id,
        year: 2020,
        type: type,
        libraryId: nil,
        runtime: .seconds(minutes * 60),
    )
}

private func fits(_ minutes: Int) -> (MediaItem) -> Bool {
    { item in item.runtime! <= .seconds(minutes * 60) }
}

final class HomeGridTests: XCTestCase {
    private var random = SystemRandomNumberGenerator()

    func testHalfMoviesHalfTvTheLongestThatFitAndFavouritesFirst() {
        // 31..70 min: only up to 60 fit
        let movies = (1...40).map { title("m\($0)", .movie, 30 + $0) }
        let episodes = (1...40).map { title("e\($0)", .episode, 10 + $0 % 20) }  // 10..29 min
        let favorites = [title("fav", .movie, 45), title("favE", .episode, 22)]
        let grid = HomeGrid.pick(
            favorites: favorites,
            rewatched: [],
            randomMovies: movies,
            randomEpisodes: episodes,
            fits: fits(60),
            random: &random,
        )
        XCTAssertEqual(grid.count, 25)
        XCTAssertEqual(grid.filter { $0.type == .movie }.count, 12)
        XCTAssertTrue(grid.allSatisfy(fits(60)))
        XCTAssertTrue(grid.contains { $0.id == "fav" } && grid.contains { $0.id == "favE" })
        // The longest movies that fit (60, 59, …), not short ones.
        XCTAssertTrue(
            grid.filter { $0.type == .movie && $0.id != "fav" }
                .allSatisfy { $0.runtime! >= .seconds(49 * 60) }
        )
    }

    func testTvFillsWhatMoviesCantAndNothingTooLongGetsIn() {
        let movies = [title("m1", .movie, 50), title("m2", .movie, 95)]
        let episodes = (1...30).map { title("e\($0)", .episode, 22) }
        let grid = HomeGrid.pick(
            favorites: [],
            rewatched: [],
            randomMovies: movies,
            randomEpisodes: episodes,
            fits: fits(60),
            random: &random,
        )
        XCTAssertEqual(grid.count, 25)
        XCTAssertEqual(grid.filter { $0.type == .movie }.map(\.id), ["m1"])
        // Shortest first: the movie (50 min) after every episode (22).
        XCTAssertEqual(grid.last?.id, "m1")
    }

    func testComingBackKeepsWhatsLeftAndSwapsWhatWasWatched() {
        let movies = (1...20).map { title("m\($0)", .movie, 30 + $0) }
        let episodes = (1...40).map { title("e\($0)", .episode, 22) }
        let first = HomeGrid.pick(
            favorites: [],
            rewatched: [],
            randomMovies: movies,
            randomEpisodes: episodes,
            fits: fits(60),
            random: &random,
        )
        let watched = first[0].id
        // Back with 30 minutes left: the watched one and the movies over 30 go; the rest stay.
        let keep = first.filter { $0.id != watched && fits(30)($0) }
        let again = HomeGrid.pick(
            favorites: [],
            rewatched: [],
            randomMovies: movies,
            randomEpisodes: episodes,
            fits: fits(30),
            keep: keep,
            exclude: [watched],
            random: &random,
        )
        XCTAssertEqual(again.count, 25)
        XCTAssertFalse(again.contains { $0.id == watched })
        XCTAssertTrue(again.allSatisfy(fits(30)))
        XCTAssertTrue(Set(keep.map(\.id)).isSubset(of: again.map(\.id)))
    }
}
