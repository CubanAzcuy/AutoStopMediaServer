import CoreUILogic
import XCTest

final class TitleFindTests: XCTestCase {
    private let titles = [
        "The Dark Knight", "Knight and Day", "Amélie", "Spider-Man", "Manhunter", "Batman",
    ]

    private func matching(_ query: String) -> [String] {
        titlesMatching(query, titles: titles, sortNames: titles).map { titles[$0] }
    }

    func testAStartComesBeforeAWordStartAndThatBeforeAnInside() {
        XCTAssertEqual(matching("knight"), ["Knight and Day", "The Dark Knight"])
        XCTAssertEqual(matching("man"), ["Manhunter", "Spider-Man", "Batman"])
    }

    func testCaseAndAccentsAreIgnored() {
        XCTAssertEqual(matching("AMELIE"), ["Amélie"])
        XCTAssertEqual(foldedForFind("Ébène"), "ebene")
    }

    func testOneLetterOnlyFindsStarts() {
        XCTAssertEqual(matching("d"), ["The Dark Knight", "Knight and Day"])
    }

    func testBlankIsEverything() {
        XCTAssertEqual(matching("  ").count, titles.count)
    }

    func testTypeAheadGoesByTheSortNameThenTheName() {
        let names = ["Alien", "The Batman", "Casino"]
        let sortNames = ["Alien", "Batman", "Casino"]
        XCTAssertEqual(typeAheadIndex("bat", titles: names, sortNames: sortNames), 1)
        XCTAssertEqual(typeAheadIndex("the b", titles: names, sortNames: sortNames), 1)
        XCTAssertNil(typeAheadIndex("x", titles: names, sortNames: sortNames))
        XCTAssertNil(typeAheadIndex("", titles: names, sortNames: sortNames))
    }

    func testAPauseStartsANewWord() {
        let first = TypeAhead().adding("a", at: .seconds(5))
        XCTAssertEqual(first.typed, "a")
        let second = first.adding("l", at: .milliseconds(5900))
        XCTAssertEqual(second.typed, "al")
        XCTAssertEqual(second.adding("b", at: .seconds(8)).typed, "b")
    }

    func testWhichKeysAListTakes() {
        XCTAssertEqual(
            listKeyOf("a", command: false, otherModifier: false, typing: false),
            .typed("a"),
        )
        XCTAssertEqual(
            listKeyOf("7", command: false, otherModifier: false, typing: false),
            .typed("7"),
        )
        XCTAssertEqual(listKeyOf("/", command: false, otherModifier: false, typing: false), .find)
        XCTAssertEqual(listKeyOf("f", command: true, otherModifier: false, typing: false), .find)
        XCTAssertNil(listKeyOf("c", command: true, otherModifier: false, typing: false))
        XCTAssertNil(listKeyOf("a", command: false, otherModifier: true, typing: false))
        XCTAssertNil(listKeyOf(" ", command: false, otherModifier: false, typing: false))
        XCTAssertEqual(
            listKeyOf(" ", command: false, otherModifier: false, typing: true),
            .typed(" "),
        )
        XCTAssertNil(listKeyOf("\r", command: false, otherModifier: false, typing: true))
        XCTAssertNil(listKeyOf(nil, command: false, otherModifier: false, typing: true))
    }
}
