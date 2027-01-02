import CoreStorageApi
import IntegrationsCommonSenseApi
import SdkApi
import XCTest

@testable import IntegrationsCommonSenseImpl

final class CandidatePagesTests: XCTestCase {
    private let arrietty = catalogItem("a1", "Arrietty", year: 2010)

    func testSlugsLikeCommonSense() {
        XCTAssertEqual(
            commonSenseSlug("Godzilla: King of the Monsters"),
            "godzilla-king-of-the-monsters",
        )
        XCTAssertEqual(commonSenseSlug("Æon Flux"), "aeon-flux")
        XCTAssertEqual(
            commonSenseSlug("How to Lose Friends & Alienate People"),
            "how-to-lose-friends-and-alienate-people",
        )
        XCTAssertEqual(commonSenseSlug("Amélie"), "amelie")
        XCTAssertEqual(commonSenseSlug("Ocean's Eleven"), "oceans-eleven")
        XCTAssertEqual(commonSenseSlug("Schindler’s List"), "schindlers-list")
        XCTAssertEqual(commonSenseSlug("WALL·E"), "wall-e")
    }

    func testAnAddressAsTypedIsNormalised() {
        let page = "https://www.commonsensemedia.org/movie-reviews/heat"
        for typed in [
            "commonsensemedia.org/movie-reviews/heat",
            "www.commonsensemedia.org/movie-reviews/heat/",
            " Https://CommonSenseMedia.org/movie-reviews/heat?utm=1#top ",
            "http://www.commonsensemedia.org/movie-reviews/heat",
        ] {
            XCTAssertEqual(normalizedReviewUrl(typed), page, typed)
        }
        XCTAssertNil(normalizedReviewUrl("example.org/movie-reviews/heat"))
        XCTAssertNil(
            normalizedReviewUrl("https://commonsensemedia.org.example.org/movie-reviews/heat")
        )
        XCTAssertNil(normalizedReviewUrl("ftp://commonsensemedia.org/movie-reviews/heat"))
        XCTAssertNil(normalizedReviewUrl("not a review"))
        XCTAssertNil(normalizedReviewUrl("commonsensemedia.org/movie-reviews/"))
    }

    func testTheModelsSuggestionsComeFirstThenTheGuesses() async {
        let model = FakeLanguageModel(
            reply:
                "Sure:\nhttps://www.commonsensemedia.org/movie-reviews/the-secret-world-of-arrietty\nthat's it"
        )
        let pages = await CandidatePages(model: model).forItem(arrietty)
        XCTAssertEqual(
            pages,
            ["the-secret-world-of-arrietty", "arrietty", "arrietty-0", "arrietty-1"]
                .map { "https://www.commonsensemedia.org/movie-reviews/\($0)" },
        )
        XCTAssertTrue(model.instructions.first?.contains("the movie \"Arrietty\" (2010)") == true)
    }

    func testAModelWithNoAnswerLeavesTheGuesses() async {
        let pages = await CandidatePages(model: FakeLanguageModel())
            .forItem(catalogItem("s1", "Bluey", year: nil, kind: .show))
        XCTAssertEqual(pages.first, "https://www.commonsensemedia.org/tv-reviews/bluey")
        XCTAssertEqual(pages.count, 3)
    }

    func testKnowsAReviewAddress() {
        XCTAssertTrue(isCommonSenseReviewUrl("https://www.commonsensemedia.org/tv-reviews/bluey"))
        XCTAssertFalse(isCommonSenseReviewUrl("https://www.commonsensemedia.org/search/bluey"))
        XCTAssertFalse(isCommonSenseReviewUrl("https://example.org/movie-reviews/bluey"))
    }
}

final class MatchingTests: XCTestCase {
    private func item(_ title: String, _ year: Int?, _ kind: CatalogKind = .movie) -> CatalogItem {
        catalogItem(title, title, year: year, kind: kind)
    }

    private func match(_ query: String, _ year: Int?, mediaType: String? = "movie")
        -> CommonSenseMatch
    {
        CommonSenseMatch(
            query: query,
            review: review(query, title: query, year: year, age: 10, mediaType: mediaType),
        )
    }

    func testSameTitleAndYearMatches() {
        XCTAssertTrue(match("Con Air", 1997).isFor(item("con air", 1997)))
    }
    func testAYearApartStillMatches() {
        XCTAssertTrue(match("Dune", 2022).isFor(item("Dune", 2021)))
    }
    func testARemakeDoesNotMatch() {
        XCTAssertFalse(match("Ghost in the Shell", 2017).isFor(item("Ghost in the Shell", 1995)))
    }
    func testAShowDoesNotMatchAMovieReview() {
        XCTAssertFalse(match("Bluey", 2019).isFor(item("Bluey", 2019, .show)))
    }
    func testAShowMatchesWhateverItsYear() {
        XCTAssertTrue(
            match("Dragon Ball", 1995, mediaType: "tv").isFor(item("Dragon Ball", 1986, .show))
        )
    }
    func testAMovieTwoYearsApartMatches() {
        XCTAssertTrue(match("Princess Mononoke", 1999).isFor(item("Princess Mononoke", 1997)))
    }

    func testATvMovieMatchesOnlyItsOwnYear() {
        XCTAssertTrue(
            match("Mr. Monk's Last Case", 2023, mediaType: "tv")
                .isFor(item("Mr. Monk's Last Case", 2023))
        )
        XCTAssertFalse(match("Bluey", 2019, mediaType: "tv").isFor(item("Bluey", 2018)))
    }

    func testAnotherTitleDoesNotMatch() {
        XCTAssertFalse(match("Bluey", 2019).isFor(item("Bluey's Big Play", 2019)))
    }
}

final class SuitableAgeTests: XCTestCase {
    func testCommonSenseWinsOverTheRating() {
        XCTAssertEqual(suitableAge(officialRating: "PG-13", commonSenseAge: 8), 8)
        XCTAssertEqual(suitableAge(officialRating: "PG", commonSenseAge: 12), 12)
    }

    func testYourOwnAgeWinsOverBoth() {
        XCTAssertEqual(suitableAge(officialRating: "PG", commonSenseAge: 8, ownAge: 15), 15)
        XCTAssertEqual(suitableAge(officialRating: nil, commonSenseAge: nil, ownAge: 6), 6)
    }

    func testEitherAloneIsEnough() {
        XCTAssertEqual(suitableAge(officialRating: "R", commonSenseAge: nil), 17)
        XCTAssertEqual(suitableAge(officialRating: nil, commonSenseAge: 6), 6)
    }

    func testUnratedHasNoAge() {
        XCTAssertNil(suitableAge(officialRating: "NR", commonSenseAge: nil))
        XCTAssertNil(suitableAge(officialRating: nil, commonSenseAge: nil))
    }

    func testReadsTvRatingsAndPrefixes() {
        XCTAssertEqual(officialRatingAge("TV-Y"), 4)
        XCTAssertEqual(officialRatingAge("G"), 5)
        XCTAssertEqual(officialRatingAge("PG"), 10)
        XCTAssertEqual(officialRatingAge("E10+"), 10)
        XCTAssertEqual(officialRatingAge("tv-y7"), 7)
        XCTAssertEqual(officialRatingAge("US-PG-13"), 13)
    }
}
