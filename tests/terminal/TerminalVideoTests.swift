import CoreOutsidePlayerApi
import Foundation
import SdkApi
import SwiftMultiplatformTerminal
import XCTest

@testable import CoreOutsidePlayerMpv
@testable import SharedApp

/// The video drawn in the terminal: the same mpv with another output, the screen lent to it, and
/// the same keys.
@MainActor
final class TerminalVideoTests: XCTestCase {
    private var folder = ""

    override func setUp() async throws { folder = newFolder() }
    override func tearDown() async throws { try? FileManager.default.removeItem(atPath: folder) }

    private func onMovies(_ world: World) async -> TerminalTest {
        let screen = await world.signedIn()
        await screen.untilShows("enter  Play")
        return screen
    }

    func testTheOptionsWords() {
        XCTAssertEqual(pictureNamed(nil), .ownWindow)
        XCTAssertEqual(pictureNamed("window"), .ownWindow)
        XCTAssertEqual(pictureNamed("terminal"), .thisTerminal)
        XCTAssertNil(pictureNamed("somewhere"))
        XCTAssertEqual(
            "\(UnknownVideoChoice(given: "somewhere"))",
            "--video is window or terminal, not “somewhere”.",
        )
    }

    func testEnterPlaysInAWindowUntilTheOtherWayIsAskedFor() async {
        let world = World(folder: folder, library: filledLibrary())
        let screen = await onMovies(world)
        XCTAssertTrue(screen.frame.contains("^T     Play in the terminal"), screen.frame)
        screen.press(.enter)
        await screen.untilShows("▶ Playing")
        XCTAssertEqual(world.mpv.last.picture, .ownWindow)
        XCTAssertFalse(screen.isScreenLent)
        screen.press(.character("q"))
        await screen.untilShows("‹Movies›")
        await world.parts.playing.finished()
    }

    func testTheOtherWayDrawsInTheTerminalWithTheSameKeysAndBackRestoresTheScreen() async {
        let world = World(folder: folder, library: filledLibrary())
        let screen = await onMovies(world)
        screen.press(.control("t"))
        await screen.until("the screen is mpv's") { _ in screen.isScreenLent }
        let mpv = world.mpv.last
        XCTAssertEqual(mpv.picture, .thisTerminal)
        XCTAssertEqual(
            mpv.arguments,
            MpvLink.terminalOptions + ["--input-ipc-server=/made-up/channel-1/player"],
        )
        XCTAssertTrue(mpv.arguments.contains("--vo=tct"))
        XCTAssertTrue(
            mpv.arguments.contains("--hwdec=auto-copy-safe"),
            "the picture is read back to draw it",
        )
        XCTAssertTrue(mpv.arguments.contains("--input-terminal=no"), "the keys stay the command's")
        XCTAssertFalse(mpv.arguments.contains("--no-terminal"))
        // The sign-in goes the same way as for a window: over the channel only.
        await screen.until("the file is loaded") { _ in !mpv.commands("loadfile").isEmpty }
        XCTAssertEqual(mpv.lastSet("http-header-fields"), "\(streamHeader): \(streamHeaderValue)")
        XCTAssertFalse(mpv.arguments.joined(separator: " ").contains(streamHeaderValue))
        XCTAssertFalse(mpv.arguments.joined(separator: " ").contains("den.media.example"))
        XCTAssertEqual(screen.frame, "", "the app draws nothing while the video has the screen")

        mpv.property("time-pos", "120")
        await screen.until("where it is, is reported") { _ in
            world.library.reports.contains { $0.event == .progress && $0.position == .seconds(120) }
        }
        screen.press(.character(" "))
        await screen.until("paused") { _ in mpv.lastSet("pause") == "true" }
        screen.press(.character(" "))
        await screen.until("playing again") { _ in mpv.lastSet("pause") == "false" }
        screen.press(.right)
        await screen.until("skipped") { _ in !mpv.commands("seek").isEmpty }
        XCTAssertEqual(mpv.commands("seek").first, ["130", "absolute+keyframes"])
        XCTAssertTrue(screen.isScreenLent)

        screen.press(.escape)
        await screen.untilShows("‹Movies›")
        XCTAssertFalse(screen.isScreenLent)
        XCTAssertTrue(screen.frame.contains("│❯   Arrival (2016)"), screen.frame)
        XCTAssertNil(screen.exitCode, "Escape was Back, not the way out")
        await world.parts.playing.finished()
        XCTAssertEqual(world.library.reports.last?.event, .stopped)
        XCTAssertTrue(mpv.hasEnded)
        XCTAssertEqual(world.mpv.placesLeft, [])
        XCTAssertFalse(screen.everythingShown.contains(streamHeaderValue))

        // Now that is the way Enter plays, and the key offers the window.
        await screen.untilShows("^T     Play in mpv's window")
        screen.press(.enter)
        await screen.until("a second player") { _ in
            world.mpv.started.count == 2 && screen.isScreenLent
        }
        XCTAssertEqual(world.mpv.last.picture, .thisTerminal)
        screen.press(.character("q"))
        await screen.untilShows("‹Movies›")
        await world.parts.playing.finished()
    }

    func testTheScreenIsTakenBackOnlyWhenMpvHasLeftIt() async {
        let world = World(folder: folder, library: filledLibrary())
        world.mpv.quitsWhenAsked = false
        let screen = await onMovies(world)
        screen.press(.control("t"))
        await screen.until("the screen is mpv's") { _ in screen.isScreenLent }
        await screen.until("the file is loaded") { _ in !world.mpv.last.commands("loadfile").isEmpty
        }
        screen.press(.character("q"))
        await screen.advance(300)
        XCTAssertFalse(world.mpv.last.hasEnded)
        XCTAssertTrue(screen.isScreenLent, "mpv is still there and may still draw")
        XCTAssertEqual(screen.frame, "")
        await screen.until("mpv is gone and the screen is the app's") { _ in !screen.isScreenLent }
        XCTAssertTrue(world.mpv.last.hasEnded)
        XCTAssertTrue(screen.frame.contains("‹Movies›"), screen.frame)
        await world.parts.playing.finished()
    }

    func testTheEndInTheTerminalGoesBackToTheList() async {
        let world = World(folder: folder, library: filledLibrary())
        world.parts.playing.picture = .thisTerminal  // as `--video terminal`
        let screen = await onMovies(world)
        XCTAssertTrue(screen.frame.contains("^T     Play in mpv's window"), screen.frame)
        screen.press(.enter)
        await screen.until("the screen is mpv's") { _ in screen.isScreenLent }
        let mpv = world.mpv.last
        await screen.until("the file is loaded") { _ in !mpv.commands("loadfile").isEmpty }
        mpv.property("time-pos", "6955")
        mpv.property("pause", "true")
        mpv.property("eof-reached", "true")
        await screen.untilShows("‹Movies›")
        XCTAssertFalse(screen.isScreenLent)
        await world.parts.playing.finished()
        XCTAssertEqual(world.library.reports.last?.event, .stopped)
        XCTAssertTrue(mpv.hasEnded)
    }

    func testAStreamThatWillNotLoadIsSaidOnTheAppsOwnScreen() async {
        let world = World(folder: folder, library: filledLibrary())
        world.mpv.refusesLoads = true
        world.parts.playing.picture = .thisTerminal
        let screen = await onMovies(world)
        screen.press(.enter)
        await screen.untilShows("Couldn't play: ")
        XCTAssertFalse(screen.isScreenLent)
        screen.press(.escape)
        await screen.untilShows("‹Movies›")
        await world.parts.playing.finished()
    }

    func testTheNextEpisodeStartsWhenTheOneBeforeHasLeftTheScreen() async {
        let world = World(folder: folder, library: filledLibrary())
        world.parts.playing.picture = .thisTerminal
        let screen = await world.signedIn()
        await screen.untilShows("Arrival (2016)")
        screen.press(.tab)
        await screen.untilShows("Severance (2022)")
        screen.press(.enter)
        await screen.untilShows("╭─ Severance · 2 ─")
        screen.press(.enter)
        await screen.until("the first episode loads") { _ in
            world.mpv.started.count == 1 && !world.mpv.last.commands("loadfile").isEmpty
        }
        world.mpv.last.property("time-pos", "5")
        await screen.until("it can go on") { _ in world.library.reports.first?.event == .started }
        await screen.advance(300)
        screen.press(.character("n"))
        await screen.until("the next episode loads") { _ in
            world.mpv.started.count == 2
                && world.mpv.last.commands("loadfile").last?.first
                    == "http://den.media.example/stream/e2"
        }
        XCTAssertEqual(world.mpv.last.startedBeside, 0, "one mpv on the screen at a time")
        XCTAssertEqual(world.mpv.last.picture, .thisTerminal)
        XCTAssertTrue(screen.isScreenLent, "lent all the way through")
        screen.press(.character("q"))
        await screen.until("the screen is the app's") { _ in !screen.isScreenLent }
        await world.parts.playing.finished()
        XCTAssertTrue(world.mpv.started.allSatisfy(\.hasEnded))
    }
}
