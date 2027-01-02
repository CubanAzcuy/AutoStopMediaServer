import Foundation
import SdkApi
import SwiftMultiplatformTerminal
import XCTest

@testable import CoreOutsidePlayerMpv
@testable import SharedApp

/// Playing in an mpv that is not real: what the terminal's screen shows and sends, what goes over
/// the channel, and what is left behind.
@MainActor
final class PlayingTests: XCTestCase {
    private var folder = ""

    override func setUp() async throws { folder = newFolder() }
    override func tearDown() async throws { try? FileManager.default.removeItem(atPath: folder) }

    /// Signed in, Arrival playing.
    private func playing(_ world: World, row: Int = 0) async -> TerminalTest {
        let screen = await world.signedIn()
        await screen.untilShows("Arrival (2016)")
        for _ in 0..<row { screen.press(.down) }
        await screen.until("the row's page") {
            $0.contains("enter  Play") || $0.contains("enter  Resume")
        }
        screen.press(.enter)
        await screen.untilShows("▶ Playing")
        return screen
    }

    private func events(_ world: World) -> [PlaybackEvent] { world.library.reports.map(\.event) }

    func testPlaySendsTheSignInOverTheChannelAndNowhereElse() async {
        let world = World(folder: folder, library: filledLibrary())
        let screen = await playing(world)
        let mpv = world.mpv.last
        XCTAssertEqual(world.mpv.started.count, 1)
        XCTAssertEqual(mpv.program, "/made-up/bin/mpv")
        XCTAssertEqual(
            mpv.arguments,
            MpvLink.options + ["--input-ipc-server=/made-up/channel-1/player"],
        )
        XCTAssertTrue(mpv.arguments.contains("--hwdec=auto-safe"))
        // The header reaches mpv as a property, before the file is loaded.
        XCTAssertEqual(mpv.lastSet("http-header-fields"), "\(streamHeader): \(streamHeaderValue)")
        XCTAssertEqual(
            mpv.commands("loadfile"),
            [["http://den.media.example/stream/m1", "replace"]],
        )
        let names = mpv.commands.map { $0[0] == "set_property" ? "set " + $0[1] : $0[0] }
        XCTAssertLessThan(
            names.firstIndex(of: "set http-header-fields")!,
            names.firstIndex(of: "loadfile")!,
        )
        XCTAssertEqual(mpv.lastSet("start"), "none")
        XCTAssertEqual(mpv.lastSet("force-media-title"), "Arrival")
        // Nowhere a person or another program could read it: not the program's words, not the
        // screen, not what scrolled away.
        XCTAssertFalse(mpv.arguments.joined(separator: " ").contains(streamHeaderValue))
        XCTAssertFalse(mpv.arguments.joined(separator: " ").contains("den.media.example"))
        XCTAssertFalse(screen.everythingShown.contains(streamHeaderValue))
        XCTAssertFalse(screen.everythingShown.contains("den.media.example/stream"))
        XCTAssertTrue(screen.frame.contains("╭─ Arrival ─"), screen.frame)
        XCTAssertTrue(
            screen.frame.contains("0:00 ──────────────────────────────────────── 1:56:00"),
            screen.frame,
        )
        XCTAssertTrue(screen.frame.contains("space pause · ←→ 10 s"), screen.frame)
        await screen.until("the start is reported") { _ in self.events(world).first == .started }
        screen.press(.character("q"))
        await world.parts.playing.finished()
    }

    func testThePositionMovesTheBarAndPauseAndSeekGoToMpv() async {
        let world = World(folder: folder, library: filledLibrary())
        let screen = await playing(world)
        let mpv = world.mpv.last
        mpv.property("time-pos", "3480")
        await screen.untilShows("58:00 ━━━━━━━━━━━━━━━━━━━━──────────────────── 1:56:00")
        await screen.until("progress is reported from there") { _ in
            world.library.reports.contains {
                $0.event == .progress && $0.position == .seconds(3480)
            }
        }

        screen.press(.character(" "))
        await screen.untilShows("⏸ Paused")
        XCTAssertEqual(mpv.lastSet("pause"), "true")
        await screen.until("the pause is reported") { _ in
            world.library.reports.last?.paused == true
        }
        screen.press(.character(" "))
        await screen.untilShows("▶ Playing")
        XCTAssertEqual(mpv.lastSet("pause"), "false")

        // An arrow skips to a keyframe nearby at once, and to the place itself when the arrows
        // rest.
        screen.press(.right, .right)
        await screen.until("both skips") { _ in mpv.commands("seek").count == 2 }
        XCTAssertEqual(
            mpv.commands("seek"),
            [["3490", "absolute+keyframes"], ["3500", "absolute+keyframes"]],
        )
        await screen.until("the exact place") { _ in
            mpv.commands("seek").last == ["3500", "absolute+exact"]
        }
        screen.press(.left)
        await screen.until("back") { _ in
            mpv.commands("seek").contains(["3490", "absolute+keyframes"])
                && mpv.commands("seek").count >= 4
        }
        screen.press(.character("q"))
        await world.parts.playing.finished()
    }

    func testResumeStartsWhereItStoppedAndRestartFromTheBeginning() async {
        let world = World(folder: folder, library: filledLibrary())
        let screen = await playing(world, row: 1)  // Dune, 62 minutes in
        XCTAssertEqual(world.mpv.last.lastSet("start"), "3720.0")
        XCTAssertTrue(screen.frame.contains("1:02:00 "), screen.frame)
        screen.press(.character("q"))
        await screen.untilShows("^B     ")
        screen.press(.control("b"))
        await screen.until("a second player") { _ in world.mpv.started.count == 2 }
        await screen.untilShows("▶ Playing")
        XCTAssertEqual(world.mpv.last.lastSet("start"), "none")
        screen.press(.character("q"))
        await world.parts.playing.finished()
    }

    func testTheEndGoesBackToTheTitleAndClosesMpv() async {
        let world = World(folder: folder, library: filledLibrary())
        let screen = await playing(world)
        let mpv = world.mpv.last
        mpv.property("time-pos", "6955")
        mpv.property("pause", "true")
        mpv.property("eof-reached", "true")
        await screen.untilShows("■ Ended")
        await screen.untilShows("‹Movies›")
        await world.parts.playing.finished()
        XCTAssertEqual(events(world).first, .started)
        XCTAssertEqual(events(world).last, .stopped)
        XCTAssertEqual(world.library.reports.last?.position, .seconds(6960))
        XCTAssertEqual(mpv.commands.last, ["quit"])
        XCTAssertTrue(mpv.hasEnded)
        XCTAssertFalse(mpv.wasStopped, "it went when asked")
        XCTAssertTrue(mpv.channelClosed)
        XCTAssertEqual(world.mpv.placesLeft, [], "nothing of the channel is left")
    }

    func testStopClosesMpvAndTheLastReportIsWaitedFor() async {
        let library = filledLibrary()
        let world = World(folder: folder, library: library)
        let screen = await playing(world)
        let mpv = world.mpv.last
        mpv.property("time-pos", "600")
        await screen.untilShows("10:00 ")
        await screen.until("the start is reported") { _ in self.events(world).first == .started }
        // A slow server: the report that it stopped is still on its way when the screen is gone.
        library.reportDelay = .milliseconds(400)
        screen.press(.character("q"))
        await screen.untilShows("‹Movies›")
        XCTAssertNotEqual(events(world).last, .stopped, "still on its way")
        await world.parts.playing.finished()
        XCTAssertEqual(events(world).last, .stopped)
        XCTAssertEqual(world.library.reports.last?.position, .seconds(600))
        XCTAssertTrue(mpv.hasEnded)
        XCTAssertEqual(world.mpv.placesLeft, [])
    }

    func testQuittingTheCommandWhilePlayingClosesMpvAndReports() async {
        let library = filledLibrary()
        let world = World(folder: folder, library: library)
        let screen = await playing(world)
        let mpv = world.mpv.last
        mpv.property("time-pos", "300")
        await screen.untilShows("5:00 ")
        await screen.until("the start is reported") { _ in self.events(world).first == .started }
        library.reportDelay = .milliseconds(300)
        screen.press(.control("c"))
        XCTAssertEqual(screen.exitCode, 130)
        // What the command does as it ends: the screen goes, then the work it registered before the
        // exit.
        screen.close()
        await world.parts.playing.finished()
        XCTAssertEqual(events(world).last, .stopped)
        XCTAssertEqual(world.library.reports.last?.position, .seconds(300))
        XCTAssertEqual(mpv.commands.last, ["quit"])
        XCTAssertTrue(mpv.hasEnded)
        XCTAssertEqual(world.mpv.placesLeft, [])
    }

    func testASeekMadeInMpvWhilePausedIsWhatTheStopReports() async {
        let world = World(folder: folder, library: filledLibrary())
        let screen = await playing(world)
        let mpv = world.mpv.last
        mpv.property("time-pos", "581")
        await screen.untilShows("9:41 ")
        await screen.until("the start is reported") { _ in self.events(world).first == .started }
        screen.press(.character(" "))
        await screen.untilShows("⏸ Paused")
        mpv.property("time-pos", "465")
        await screen.untilShows("7:45 ")
        screen.press(.character("q"))
        await screen.untilShows("‹Movies›")
        await world.parts.playing.finished()
        XCTAssertEqual(events(world).last, .stopped)
        XCTAssertEqual(world.library.reports.last?.position, .seconds(465))
    }

    func testClosingMpvsWindowIsAStop() async {
        let world = World(folder: folder, library: filledLibrary())
        let screen = await playing(world)
        let mpv = world.mpv.last
        mpv.property("time-pos", "900")
        await screen.untilShows("15:00 ")
        await screen.until("the start is reported") { _ in self.events(world).first == .started }
        mpv.end()
        await screen.untilShows("‹Movies›")
        await world.parts.playing.finished()
        XCTAssertEqual(events(world).last, .stopped)
        XCTAssertEqual(world.library.reports.last?.position, .seconds(900))
        XCTAssertEqual(world.mpv.placesLeft, [])
    }

    func testAnMpvThatWillNotQuitIsStopped() async {
        let world = World(folder: folder, library: filledLibrary())
        world.mpv.quitsWhenAsked = false
        let screen = await playing(world)
        screen.press(.character("q"))
        await screen.untilShows("‹Movies›")
        await world.parts.playing.finished()
        XCTAssertTrue(world.mpv.last.wasStopped)
        XCTAssertTrue(world.mpv.last.hasEnded)
        XCTAssertEqual(world.mpv.placesLeft, [])
    }

    func testWithoutMpvPlaySaysHowToGetIt() async {
        let world = World(folder: folder, library: filledLibrary(), hasMpv: false)
        let screen = await world.signedIn()
        await screen.untilShows("enter  Play")
        screen.press(.enter)
        await screen.untilShows(
            "mpv is not installed, and it plays the video. Install it with: made-up-installer mpv"
        )
        XCTAssertTrue(screen.frame.contains("‹Movies›"), "still on the list")
        XCTAssertNil(screen.exitCode)
        XCTAssertEqual(world.mpv.started.count, 0)
    }

    func testAStreamThatWillNotLoadSaysSoAndBackStillWorks() async {
        let world = World(folder: folder, library: filledLibrary())
        world.mpv.refusesLoads = true
        let screen = await world.signedIn()
        await screen.untilShows("enter  Play")
        screen.press(.enter)
        await screen.untilShows("Couldn't play: ")
        XCTAssertFalse(
            screen.everythingShown.contains("den.media.example/stream"),
            "the reason names no address",
        )
        screen.press(.escape)
        await screen.untilShows("‹Movies›")
        await world.parts.playing.finished()
        XCTAssertTrue(world.mpv.last.hasEnded)
    }

    func testNextEpisodeIsAnotherPlayerAndTheFirstIsClosed() async {
        let world = World(folder: folder, library: filledLibrary())
        let screen = await world.signedIn()
        await screen.untilShows("Arrival (2016)")
        screen.press(.tab)
        await screen.untilShows("Severance (2022)")
        screen.press(.enter)
        await screen.untilShows("╭─ Severance · 2 ─")
        screen.press(.enter)
        await screen.untilShows("▶ Playing")
        await screen.untilShows("p n episode")
        screen.press(.character("n"))
        await screen.until("the next episode loads") { _ in
            world.mpv.started.count == 2
                && world.mpv.last.commands("loadfile").last?.first
                    == "http://den.media.example/stream/e2"
        }
        await screen.untilShows("╭─ Half Loop ─")
        XCTAssertTrue(
            world.mpv.started[0].hasEnded || world.mpv.started[0].commands.last == ["quit"]
        )
        screen.press(.character("q"))
        await world.parts.playing.finished()
        XCTAssertTrue(world.mpv.started.allSatisfy(\.hasEnded))
        XCTAssertEqual(world.mpv.placesLeft, [])
    }
}
