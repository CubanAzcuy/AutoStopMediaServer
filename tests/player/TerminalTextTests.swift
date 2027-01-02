import CoreUILogic
import XCTest

@testable import FeaturePlayerImpl

/// The player's bar as text, and the key that steps through a choice.
final class TerminalTextTests: XCTestCase {
    func testTheBarFillsWithWhatHasPlayed() {
        XCTAssertEqual(barText(0, of: 1000, cells: 4), "────")
        XCTAssertEqual(barText(500, of: 1000, cells: 4), "━━──")
        XCTAssertEqual(barText(1000, of: 1000, cells: 4), "━━━━")
        XCTAssertEqual(barText(5000, of: 1000, cells: 4), "━━━━", "past the end is the end")
        XCTAssertEqual(barText(-5, of: 1000, cells: 4), "────")
    }

    func testTheBarIsEmptyWhileTheLengthIsNotKnown() {
        XCTAssertEqual(barText(500, of: 0, cells: 3), "───")
        XCTAssertEqual(barText(500, of: 1000, cells: 0), "")
    }

    func testTheNextOptionGoesRoundToTheFirst() {
        let options = [
            PlaybackOption(id: nil, label: "Off"), PlaybackOption(id: "en", label: "English"),
            PlaybackOption(id: "es", label: "Spanish"),
        ]
        XCTAssertEqual(nextOption(PlaybackChoice(options: options, selectedId: nil))?.id, "en")
        XCTAssertEqual(nextOption(PlaybackChoice(options: options, selectedId: "en"))?.id, "es")
        XCTAssertNil(nextOption(PlaybackChoice(options: options, selectedId: "es"))?.id)
        XCTAssertEqual(
            nextOption(PlaybackChoice(options: options, selectedId: "es"))?.label,
            "Off",
        )
    }

    func testAChoiceWithOneOptionHasNoNext() {
        XCTAssertNil(
            nextOption(
                PlaybackChoice(
                    options: [PlaybackOption(id: "en", label: "English")],
                    selectedId: "en",
                )
            )
        )
    }
}
