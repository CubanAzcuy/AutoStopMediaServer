import Foundation
import SdkApi
import SwiftMultiplatformTerminal
import XCTest

@testable import SharedApp

/// The Search tab: the presenter's own search and Ask AI, drawn.
@MainActor
final class SearchTests: XCTestCase {
    private var folder = ""

    override func setUp() async throws { folder = newFolder() }
    override func tearDown() async throws { try? FileManager.default.removeItem(atPath: folder) }

    private func onSearch(_ world: World) async -> TerminalTest {
        let screen = await world.signedIn()
        await screen.untilShows("Arrival (2016)")
        screen.press(.backTab)
        await screen.untilShows("‹Search›")
        await screen.untilShows("Type what to look for.")
        return screen
    }

    func testTypingSearchesAndTheSelectedResultsPageIsBesideIt() async {
        let world = World(folder: folder, library: filledLibrary())
        let screen = await onSearch(world)
        XCTAssertTrue(screen.frame.contains("enter search, then open"), screen.frame)
        screen.type("e")
        // Dune, Heat, Severance: movies and shows together
        await screen.untilShows("╭─ Results for e · 3 ─")
        screen.type("at")
        await screen.untilShows("╭─ Results for eat · 1 ─")
        XCTAssertTrue(screen.frame.contains("│❯ ✓ Heat (1995)"), screen.frame)
        await screen.untilShows("A detective and a thief")
        XCTAssertFalse(screen.frame.contains("^A"), "no model, no Ask AI")
        XCTAssertEqual(
            world.library.asked("search eat"),
            1,
            "searched once, after the pause in typing",
        )
        // The results for what was typed are here: Enter is the row's.
        await screen.untilShows("enter  Play")
        screen.press(.enter)
        await screen.untilShows("▶ Playing")
        guard world.mpv.started.count == 1 else { return XCTFail("no player") }
        XCTAssertEqual(
            world.mpv.last.commands("loadfile").last?.first,
            "http://den.media.example/stream/m3",
        )
        screen.press(.character("q"))
        await screen.untilShows("╭─ Results for eat · 1 ─")
        await world.parts.playing.finished()
    }

    func testEnterRightAfterTypingSearchesAtOnce() async {
        let world = World(folder: folder, library: filledLibrary())
        let screen = await onSearch(world)
        screen.type("dune")
        screen.press(.enter)
        await screen.until("searched as pressed") { _ in world.library.asked("search dune") >= 1 }
        await screen.untilShows("╭─ Results for dune · 1 ─")
        XCTAssertEqual(world.mpv.started.count, 0, "that Enter searched; it played nothing")
        await screen.advance(600)
        XCTAssertEqual(world.mpv.started.count, 0)
    }

    func testAShowAmongTheResultsOpensItsEpisodesAndBackReturnsToTheResults() async {
        let world = World(folder: folder, library: filledLibrary())
        let screen = await onSearch(world)
        screen.type("sever")
        await screen.untilShows("│❯   Severance (2022)")
        await screen.untilShows("enter  Episodes")
        screen.press(.enter)
        await screen.untilShows("╭─ Severance · 2 ─")
        screen.press(.escape)
        await screen.untilShows("╭─ Results for sever · 1 ─")
        XCTAssertNil(screen.exitCode)
        XCTAssertTrue(screen.frameShowingInverse.contains("│sever[ ]"), screen.frameShowingInverse)
    }

    func testAskAiShowsThinkingThenWhatItPicked() async {
        let model = FakeModel(reply: "Arrival (2016)")
        model.hold = true
        let world = World(folder: folder, library: filledLibrary(), model: model)
        let screen = await onSearch(world)
        XCTAssertFalse(screen.frame.contains("^A"), "nothing to ask about yet")
        screen.type("the one where they learn the visitors' language")
        await screen.untilShows("^A  Ask AI what this is")
        screen.press(.control("a"))
        await screen.untilShows("Working out what you meant…")
        XCTAssertEqual(model.instructions.count, 1)
        model.hold = false
        await screen.untilShows("╭─ Best matches · 1 ─")
        XCTAssertTrue(screen.frame.contains("You asked: “the one where they"), screen.frame)
        XCTAssertTrue(screen.frame.contains("Looked for: Arrival"), screen.frame)
        XCTAssertTrue(screen.frame.contains("│❯   Arrival (2016)"), screen.frame)
        XCTAssertFalse(screen.frame.contains("^A  Ask AI"), "asked already")
        await screen.untilShows("A linguist is asked")
    }

    func testAModelThatCannotAnswerLeavesThePlainSearch() async {
        let world = World(folder: folder, library: filledLibrary(), model: FakeModel(reply: nil))
        let screen = await onSearch(world)
        screen.type("something with sand")
        await screen.untilShows("^A  Ask AI what this is")
        screen.press(.control("a"))
        await screen.untilShows("Nothing found for something with sand")
        XCTAssertNil(screen.exitCode)
    }

    func testASearchTheServerRefusesSaysSo() async {
        let library = filledLibrary()
        library.searchFails = true
        let world = World(folder: folder, library: library)
        let screen = await onSearch(world)
        screen.type("dune")
        screen.press(.enter)
        await screen.until("the failure is said") {
            !$0.contains("Type what to look for.") && !$0.contains("Searching for")
        }
        XCTAssertFalse(screen.frame.contains("Dune (2021)"), screen.frame)
        print("SEARCH FAILURE FRAME\n" + screen.frame)
    }
}
