import CoreUILogic
import XCTest

final class ShelfTests: XCTestCase {
    func testCardSizes() {
        XCTAssertEqual(
            posterCardSize(device: .tv, window: .expanded),
            CardSize(width: 80, height: 120),
        )
        XCTAssertEqual(
            posterCardSize(device: .phone, window: .compact),
            CardSize(width: 110, height: 165),
        )
        XCTAssertEqual(
            posterCardSize(device: .desk, window: .expanded),
            CardSize(width: 120, height: 180),
        )
        XCTAssertEqual(
            wideCardSize(device: .tv, window: .expanded),
            CardSize(width: 200, height: 112.5),
        )
        for window in [WindowClass.compact, .medium] {
            let wide = wideCardSize(device: .phone, window: window)
            XCTAssertEqual(wide.width / wide.height, 16.0 / 9.0, accuracy: 0.01)
        }
        XCTAssertEqual(personCardSize(device: .tv), 100)
        XCTAssertEqual(personCardSize(device: .phone), 76)
    }

    func testSpotlightSizes() {
        XCTAssertEqual(
            spotlightCardSize(device: .tv, window: .expanded, windowWidth: 960),
            CardSize(width: 685, height: 400),
        )
        XCTAssertEqual(
            spotlightCardSize(device: .phone, window: .compact, windowWidth: 360),
            CardSize(width: 328, height: 223),
        )
        XCTAssertEqual(
            spotlightCardSize(device: .desk, window: .expanded, windowWidth: 1200),
            CardSize(width: 600, height: 350),
        )
        XCTAssertEqual(
            spotlightCardSize(device: .desk, window: .medium, windowWidth: 700),
            CardSize(width: 411, height: 240),
        )
        XCTAssertEqual(
            spotlightCardSize(device: .desk, window: .expanded, windowWidth: 2400),
            CardSize(width: 760, height: 444),
        )
    }

    func testGridColumns() {
        XCTAssertEqual(posterGridColumns(device: .tv, window: .expanded, windowWidth: 960), 5)
        XCTAssertEqual(posterGridColumns(device: .phone, window: .compact, windowWidth: 360), 3)
        XCTAssertEqual(posterGridColumns(device: .phone, window: .compact, windowWidth: 599), 3)
        // 600 - 48 = 552; (552 + 16) / 166 = 3
        XCTAssertEqual(posterGridColumns(device: .desk, window: .medium, windowWidth: 600), 3)
        // 1143 - 64 = 1079; 1095 / 166 = 6
        XCTAssertEqual(posterGridColumns(device: .desk, window: .expanded, windowWidth: 1143), 6)
        XCTAssertEqual(posterGridColumns(device: .desk, window: .expanded, windowWidth: 1920), 11)
    }

    func testOnlyARemoteLoopsALongRow() {
        XCTAssertTrue(shelfLoops(device: .tv, count: 11))
        XCTAssertFalse(shelfLoops(device: .tv, count: 10))
        XCTAssertFalse(shelfLoops(device: .phone, count: 30))
        XCTAssertFalse(shelfLoops(device: .desk, count: 30))
    }

    func testOncePerTitle() {
        let cards = [
            ShelfCard(id: "a", title: "First"), ShelfCard(id: "b", title: "Second"),
            ShelfCard(id: "a", title: "Again"),
        ]
        XCTAssertEqual(cards.oncePerTitle().map(\.title), ["First", "Second"])
        XCTAssertEqual([ShelfCard]().oncePerTitle(), [])
    }

    func testProgressAndWidePicture() {
        XCTAssertNil(ShelfCard(id: "a", title: "A").shownProgress)
        XCTAssertNil(ShelfCard(id: "a", title: "A", progress: 0).shownProgress)
        XCTAssertEqual(ShelfCard(id: "a", title: "A", progress: 0.4).shownProgress, 0.4)
        XCTAssertEqual(ShelfCard(id: "a", title: "A", progress: 1.7).shownProgress, 1)
        XCTAssertEqual(
            ShelfCard(id: "a", title: "A", posterUrl: "poster", backdropUrl: "backdrop")
                .widePicture,
            "backdrop",
        )
        XCTAssertEqual(ShelfCard(id: "a", title: "A", posterUrl: "poster").widePicture, "poster")
    }

    func testLetterIndex() {
        let letters = letterIndexOf(["9 Lives", "Arrival", "Arrow", "Élite", "Zodiac"])
        XCTAssertEqual(railLetters.count, 27)
        XCTAssertEqual(letters.count, 27)
        XCTAssertEqual(letters[nonLetter], LetterStart(index: 0, hasItems: true))
        XCTAssertEqual(letters["A"], LetterStart(index: 1, hasItems: true))
        XCTAssertEqual(letters["B"], LetterStart(index: 3, hasItems: false))
        XCTAssertEqual(letters["E"], LetterStart(index: 3, hasItems: true))
        XCTAssertEqual(letters["F"], LetterStart(index: 4, hasItems: false))
        XCTAssertEqual(letters["Z"], LetterStart(index: 4, hasItems: true))
    }

    func testLetterIndexOfNothingAndTheEnd() {
        let empty = letterIndexOf([])
        XCTAssertEqual(empty[nonLetter], LetterStart(index: 0, hasItems: false))
        XCTAssertEqual(empty["Q"], LetterStart(index: 0, hasItems: false))
        XCTAssertEqual(
            letterIndexOf(["Alien", "Brazil"])["Z"],
            LetterStart(index: 1, hasItems: false),
        )
    }

    func testLetterOf() {
        XCTAssertEqual(letterOf("élite"), "E")
        XCTAssertNil(letterOf("9"))
        XCTAssertNil(letterOf(""))
        XCTAssertNil(letterOf("Ω"))
    }
}
