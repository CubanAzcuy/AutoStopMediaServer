import SdkApi
import XCTest

@testable import FeatureHomeImpl

private func movie(_ id: String) -> MediaItem {
    MediaItem(id: id, name: id, year: nil, type: .movie, libraryId: nil)
}

private let resumed = movie("resumed")
private let newest = [movie("new1"), movie("new2"), movie("new3"), movie("new4")]
private let favorite = movie("favorite")
private let randomMovie = movie("random")

final class SpotlightsTests: XCTestCase {
    private func ids(_ shelves: Shelves, favorites: [MediaItem], randomMovies: [MediaItem])
        -> [String]
    {
        var random = SystemRandomNumberGenerator()
        return spotlightsOf(
            shelves: shelves,
            favorites: favorites,
            randomMovies: randomMovies,
            random: &random,
        )
        .map(\.id)
    }

    func testContinueWatchingThenThreeNewestThenAFavourite() {
        let shelves = shelvesOf((.continueWatching, [resumed]), (.latest, newest))
        XCTAssertEqual(
            ids(shelves, favorites: [favorite], randomMovies: [randomMovie]),
            ["resumed", "new1", "new2", "new3", "favorite"],
        )
    }

    func testNoFavouritesMeansARandomMovie() {
        XCTAssertEqual(
            ids(shelvesOf((.latest, [newest[0]])), favorites: [], randomMovies: [randomMovie]),
            ["new1", "random"],
        )
    }

    func testAnItemIsNeverInTwice() {
        // What's being continued was also just added, and is the only favourite.
        let shelves = shelvesOf((.continueWatching, [resumed]), (.latest, [resumed] + newest))
        XCTAssertEqual(
            ids(shelves, favorites: [resumed], randomMovies: [resumed, randomMovie]),
            ["resumed", "new1", "new2", "new3", "random"],
        )
    }

    func testANewUserGetsJustARandomMovie() {
        XCTAssertEqual(ids(Shelves(), favorites: [], randomMovies: [randomMovie]), ["random"])
    }
}
