// swiftlint:disable line_length - test fixtures and expected output, kept as they are on the wire or the screen
import Foundation
import SdkApi
import SwiftMultiplatformTerminal
import XCTest

@testable import SharedApp

/// A show opened from a list: its episodes take the left panel.
@MainActor
final class EpisodesTests: XCTestCase {
    private var folder = ""

    override func setUp() async throws { folder = newFolder() }
    override func tearDown() async throws { try? FileManager.default.removeItem(atPath: folder) }

    /// Two shows, so that coming back to "the same row" says something.
    private func library() -> FakeLibrary {
        let library = filledLibrary()
        library.set(
            .shows,
            [
                MediaItem(
                    id: "s0",
                    name: "Andor",
                    year: 2022,
                    type: .series,
                    libraryId: nil,
                    overview: "A thief becomes a rebel.",
                ), severance,
            ],
        )
        return library
    }

    private func onShows(_ world: World, columns: Int = 100, rows: Int = 22) async -> TerminalTest {
        let screen = await world.signedIn(columns: columns, rows: rows)
        await screen.untilShows("Arrival (2016)")
        screen.press(.tab)
        await screen.untilShows("Severance (2022)")
        return screen
    }

    func testOpeningAShowReplacesTheLeftPanelAndMovingChangesTheRight() async {
        let world = World(folder: folder, library: library())
        let screen = await onShows(world)
        screen.press(.down)
        await screen.untilShows("Office workers whose memories")
        screen.press(.enter)
        await screen.untilShows("╭─ Severance · 2 ─")
        await screen.untilShows("Someone new arrives on the severed floor.")
        XCTAssertEqual(
            screen.frame,
            """
             Movies   ‹Shows›   Search                                                                 Ana · Den
            ╭─ Severance · 2 ──────────────────────╮╭─ Good News About Hell ───────────────────────────────────╮
            │❯ S1 · E1 · 57m Good News About Hell  ││ 2022 · 57m                                               │
            │  S1 · E2 · 53m Half Loop             ││                                                          │
            │                                      ││ Someone new arrives on the severed floor.                │
            │                                      ││                                                          │
            │                                      ││ enter  Play                                              │
            │                                      ││ ^T     Play in the terminal                              │
            │                                      ││ ^B     Restart                                           │
            │                                      ││ ^W     Mark watched                                      │
            │                                      ││ ^F     Add to favourites                                 │
            │                                      ││                                                          │
            │                                      ││                                                          │
            │                                      ││                                                          │
            │                                      ││                                                          │
            │                                      ││                                                          │
            │                                      ││                                                          │
            ╰──────────────────────────────────────╯╰──────────────────────────────────────────────────────────╯
            ╭─ Find in Severance ──────────────────────────────────────────────────────────────────────────────╮
            │ type to find an episode                                                                          │
            ╰──────────────────────────────────────────────────────────────────────────────────────────────────╯
            esc back · ↑↓ episode · enter play · ^T other way · ^F favourite · ^W watched · ^D ^U page
            """,
        )
        screen.press(.down)
        XCTAssertTrue(screen.frame.contains("│❯ S1 · E2 · 53m Half Loop"), screen.frame)
        await screen.untilShows("The team is shown what the work is for.")
        XCTAssertTrue(screen.frame.contains("╭─ Half Loop ─"), screen.frame)
    }

    func testBackReturnsToTheSameRowAndEscapeInsideAShowDoesNotQuit() async {
        let world = World(folder: folder, library: library())
        let screen = await onShows(world)
        screen.press(.down, .enter)
        await screen.untilShows("╭─ Severance · 2 ─")
        screen.press(.escape)
        await screen.untilShows("╭─ Shows · 2 ─")
        XCTAssertNil(screen.exitCode)
        XCTAssertFalse(screen.frame.contains("Press Esc again to quit."), screen.frame)
        XCTAssertTrue(screen.frame.contains("│❯   Severance (2022)"), screen.frame)
        // What was in the find box is still there on the way back.
        screen.type("sev")
        await screen.untilShows("╭─ Shows · 1 ─")
        screen.press(.enter)
        await screen.untilShows("╭─ Severance · 2 ─")
        screen.press(.escape)
        await screen.untilShows("╭─ Shows · 1 ─")
        XCTAssertTrue(screen.frameShowingInverse.contains("│sev[ ]"), screen.frameShowingInverse)
        // Right goes in only with an empty box, where the arrow has nothing to move in; Left comes
        // back out.
        screen.press(.backspace, .backspace, .backspace)
        await screen.untilShows("type to find a title")
        await screen.untilShows("╭─ Shows · 2 ─")
        screen.press(.down, .right)
        await screen.untilShows("╭─ Severance · 2 ─")
        screen.press(.left)
        await screen.untilShows("╭─ Shows · 2 ─")
        XCTAssertTrue(screen.frame.contains("│❯   Severance (2022)"), screen.frame)
        XCTAssertNil(screen.exitCode)
    }

    func testTheBoxFindsAmongTheEpisodesAndEscapeEmptiesItFirst() async {
        let world = World(folder: folder, library: library())
        let screen = await onShows(world)
        screen.press(.down, .enter)
        await screen.untilShows("╭─ Severance · 2 ─")
        screen.type("loop")
        await screen.untilShows("╭─ Severance · 1 ─")
        XCTAssertTrue(screen.frame.contains("│❯ S1 · E2 · 53m Half Loop"), screen.frame)
        XCTAssertFalse(screen.frame.contains("Good News About Hell"), screen.frame)
        screen.type("zz")
        await screen.untilShows("No episode matches “loopzz”.")
        screen.press(.escape)
        await screen.untilShows("╭─ Severance · 2 ─")
        screen.press(.escape)
        await screen.untilShows("╭─ Shows · 2 ─")
    }

    func testEnterOnAnEpisodePlaysThatEpisodeAndComingBackKeepsItsRow() async {
        let world = World(folder: folder, library: library())
        let screen = await onShows(world)
        screen.press(.down, .enter)
        await screen.untilShows("╭─ Severance · 2 ─")
        screen.press(.down, .enter)
        await screen.untilShows("▶ Playing")
        XCTAssertEqual(
            world.mpv.last.commands("loadfile").last?.first,
            "http://den.media.example/stream/e2",
        )
        XCTAssertTrue(screen.frame.contains("╭─ Half Loop ─"), screen.frame)
        screen.press(.character("q"))
        await screen.untilShows("╭─ Severance · 2 ─")
        XCTAssertTrue(screen.frame.contains("│❯ S1 · E2 · 53m Half Loop"), screen.frame)
        await world.parts.playing.finished()
    }

    func testPlayOnTheShowRowIsThePresentersOwn() async {
        let world = World(folder: folder, library: library())
        let screen = await onShows(world)
        screen.press(.down)
        await screen.untilShows("^P     Play")
        screen.press(.control("p"))
        await screen.untilShows("▶ Playing")
        XCTAssertEqual(
            world.mpv.last.commands("loadfile").last?.first,
            "http://den.media.example/stream/e1",
        )
        screen.press(.character("q"))
        await screen.untilShows("╭─ Shows · 2 ─")
        await world.parts.playing.finished()
    }

    func testNarrowAShowStillFits() async {
        let world = World(folder: folder, library: library())
        let screen = await onShows(world, columns: 40, rows: 30)
        screen.press(.down, .enter)
        await screen.untilShows("╭─ Severance · 2 ─")
        await screen.untilShows("Someone new arrives")
        let lines = screen.frame.split(separator: "\n", omittingEmptySubsequences: false)
            .map(String.init)
        XCTAssertEqual(lines.count, 30)
        XCTAssertTrue(lines.allSatisfy { textWidth($0) <= 40 }, screen.frame)
        XCTAssertEqual(lines[1], "╭─ Severance · 2 ──────────────────────╮")
        XCTAssertEqual(lines[2], "│❯ S1 · E1 · 57m Good News About Hell  │")
        XCTAssertEqual(lines[11], "╭─ Good News About Hell ───────────────╮")
        XCTAssertTrue(lines[29].hasPrefix("esc back · "), lines[29])
    }
}
