import CoreUILogic
import SdkApi
import XCTest

final class MediaFactsTests: XCTestCase {
    func testTheFactsBesideTheBadgesLeaveOutWhatTheBadgesSay() {
        let item = MediaItem(
            id: "a",
            name: "A",
            year: 1992,
            type: .movie,
            libraryId: nil,
            genres: ["Western", "Drama", "Crime"],
            officialRating: "R",
            runtime: .seconds(7800),
        )
        XCTAssertEqual(factsBesideBadgesOf(item), "1992 · 2h 10m · Western, Drama")
        XCTAssertEqual(factsLineOf(item), "1992 · R · 2h 10m · Western, Drama")
        XCTAssertEqual(badgesOf(item), [.ageRating("R")])
    }

    func testNothingKnownIsNothingSaid() {
        let item = MediaItem(id: "a", name: "A", year: nil, type: .movie, libraryId: nil)
        XCTAssertEqual(factsBesideBadgesOf(item), "")
        XCTAssertEqual(badgesOf(item), [])
    }
}
