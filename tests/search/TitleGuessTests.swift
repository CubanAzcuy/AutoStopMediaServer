import XCTest

@testable import FeatureSearchImpl

final class TitleGuessTests: XCTestCase {
    func testTitleAndYear() {
        XCTAssertEqual(
            parseTitleGuess("The Martian (2015)"),
            TitleGuess(title: "The Martian", year: 2015),
        )
    }

    func testDecorationAndLabelsAreDropped() {
        XCTAssertEqual(
            parseTitleGuess("**Title: \"Con Air\" (1997)**"),
            TitleGuess(title: "Con Air", year: 1997),
        )
    }

    func testNoYearKeepsTheTitle() {
        XCTAssertEqual(
            parseTitleGuess("Breaking Bad"),
            TitleGuess(title: "Breaking Bad", year: nil),
        )
    }

    func testAListBecomesGuessesInOrder() {
        let answer =
            """
            Here are 5 movies:\n1. Con Air (1997)\n2. **Face/Off (1997)**\n- The Rock \
            (1996)\n\n1. Con Air (1997)
            """
        XCTAssertEqual(
            parseTitleGuesses(answer),
            [
                TitleGuess(title: "Con Air", year: 1997),
                TitleGuess(title: "Face/Off", year: 1997),
                TitleGuess(title: "The Rock", year: 1996),
            ],
        )
    }

    func testTalkAroundTheListIsntATitle() {
        let answer =
            """
            Sure, here are some guesses.\n**1. Con Air (1997)**\nI think it is the one with the \
            plane\n
            """
            + "That description sounds a lot like a prison film.\n* Here (2024)"
        XCTAssertEqual(
            parseTitleGuesses(answer),
            [TitleGuess(title: "Con Air", year: 1997), TitleGuess(title: "Here", year: 2024)],
        )
        XCTAssertNil(parseTitleGuess("Okay."))
    }

    func testAtMostFiveGuesses() {
        let answer = (1...8).map { "Film \($0) (200\($0))" }.joined(separator: "\n")
        XCTAssertEqual(parseTitleGuesses(answer).count, maxGuesses)
    }

    func testAnEmptyAnswerIsNoGuesses() {
        XCTAssertNil(parseTitleGuess("  "))
        XCTAssertEqual(parseTitleGuesses("  \n "), [])
    }

    func testThePromptEndsWithTheDescription() {
        XCTAssertTrue(
            titlePrompt(" a heist in a dream ")
                .hasSuffix("Description: a heist in a dream\nAnswer:\n")
        )
    }
}
