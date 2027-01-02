// swiftlint:disable line_length - test fixtures and expected output, kept as they are on the wire or the screen
import CoreHostApi
import CoreStorageImpl
import DataAccountApi
import FeatureAccountsApi
import FeatureSettingsApi
import Foundation
import SdkApi
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal
import XCTest

@testable import SharedApp

@MainActor
final class HourGlassTerminalTests: XCTestCase {
    private var folder = ""

    override func setUp() async throws { folder = newFolder() }
    override func tearDown() async throws { try? FileManager.default.removeItem(atPath: folder) }

    /// Signs Ana in to the Den with her name and password, as a person would.
    private func signedIn(_ world: World, columns: Int = 100, rows: Int = 24) async -> TerminalTest
    {
        let screen = world.open(columns: columns, rows: rows)
        await screen.untilShows("Which kind of server?")
        screen.press(.enter)
        await screen.untilShows("The address of the Jellyfin server")
        screen.type("den.media.example")
        screen.press(.enter)
        await screen.untilShows("Sign in to Den")
        screen.type("Ana")
        screen.press(.tab)
        screen.type(world.jellyfin.goodPassword)
        screen.press(.enter)
        await screen.untilShows("‹Movies›")
        return screen
    }

    func testFirstRunShowsAddAServer() async {
        let screen = World(folder: folder).open()
        await screen.untilShows("Which kind of server?")
        XCTAssertTrue(screen.frame.contains("╭─ Add a server ─"), screen.frame)
        XCTAssertTrue(screen.frame.contains("❯ Jellyfin  by its address"), screen.frame)
        XCTAssertTrue(screen.frame.contains("  Plex  with a code at plex.tv/link"), screen.frame)
        // Escape on the first screen: once says how, twice quits.
        screen.press(.escape)
        XCTAssertNil(screen.exitCode)
        XCTAssertTrue(screen.frame.contains("Press Esc again to quit."), screen.frame)
        screen.press(.escape)
        XCTAssertEqual(screen.exitCode, 0)
    }

    func testJellyfinByNameAndPasswordWhichIsNeverShown() async {
        let world = World(folder: folder, library: filledLibrary())
        let screen = world.open()
        await screen.untilShows("Which kind of server?")
        screen.press(.enter)
        await screen.untilShows("The address of the Jellyfin server")
        screen.type("den.media.example")
        screen.press(.enter)
        await screen.untilShows("Sign in to Den")
        screen.type("Ana")
        screen.press(.tab)
        screen.type("wrong-guess")
        XCTAssertTrue(screen.frame.contains("│•••••••••••"), screen.frame)
        XCTAssertFalse(screen.everythingShown.contains("wrong-guess"))
        screen.press(.enter)
        await screen.untilShows("Wrong name or password")
        for _ in "wrong-guess" { screen.press(.backspace) }
        screen.type(world.jellyfin.goodPassword)
        screen.press(.enter)
        await screen.untilShows("‹Movies›")
        XCTAssertFalse(screen.everythingShown.contains(world.jellyfin.goodPassword))
        XCTAssertFalse(screen.everythingShown.contains("token-password"))
        XCTAssertNotNil(world.signIns.signedIn)
        await screen.untilShows("Ana · Den")
    }

    func testJellyfinByQuickConnectCode() async {
        let world = World(folder: folder, library: filledLibrary())
        let screen = world.open()
        await screen.untilShows("Which kind of server?")
        screen.press(.enter)
        await screen.untilShows("The address of the Jellyfin server")
        screen.type("den.media.example")
        screen.press(.enter)
        await screen.untilShows("Sign in to Den")
        screen.press(.control("k"))  // a code instead of a password
        await screen.untilShows("K 7 Q 1")
        XCTAssertTrue(
            screen.frame.contains("open Quick Connect and enter this code"),
            screen.frame,
        )
        XCTAssertTrue(screen.frame.contains("Waiting for it to be approved"), screen.frame)
        world.jellyfin.approved = true
        await screen.untilShows("‹Movies›")
        await screen.untilShows("Arrival (2016)")
    }

    func testPlexByTheCodeAtPlexTvLink() async {
        let world = World(folder: folder, library: filledLibrary())
        world.plex.accountServerList = [
            AccountServer(
                id: "attic",
                name: "Attic",
                owned: true,
                addresses: ["http://attic.media.example"],
                accessToken: "token-attic",
            )
        ]
        let screen = world.open()
        await screen.untilShows("Which kind of server?")
        screen.press(.down, .enter)
        await screen.untilShows("K 7 Q 1")
        XCTAssertTrue(
            screen.frame.contains("Open https://plex.tv/link on a phone or computer"),
            screen.frame,
        )
        screen.press(.control("o"))
        XCTAssertEqual(world.links.asked, ["https://plex.tv/link"])
        world.plex.approved = true
        await screen.untilShows("‹Movies›")
        await screen.untilShows("Ana · Attic")
        XCTAssertFalse(screen.everythingShown.contains("token-"))
    }

    func testMoviesFillAndMovingTheSelectionChangesTheTitle() async {
        let world = World(folder: folder, library: filledLibrary())
        let screen = await signedIn(world, rows: 20)
        await screen.untilShows("Arrival (2016)")
        await screen.untilShows("enter  Play")
        XCTAssertEqual(
            screen.frame,
            """
            ‹Movies›   Shows    Search                                                                 Ana · Den
            ╭─ Movies · 3 ─────────────────────────╮╭─ Arrival ────────────────────────────────────────────────╮
            │❯   Arrival (2016)                    ││ PG-13 · 2016 · 1h 56m · Science Fiction                  │
            │  ◐ Dune (2021)                       ││                                                          │
            │  ✓ Heat (1995)                       ││ A linguist is asked to speak with visitors whose ships   │
            │                                      ││ hang over twelve places on Earth.                        │
            │                                      ││                                                          │
            │                                      ││ enter  Play                                              │
            │                                      ││ ^T     Play in the terminal                              │
            │                                      ││ ^B     Restart                                           │
            │                                      ││ ^W     Mark watched                                      │
            │                                      ││ ^F     Add to favourites                                 │
            │                                      ││                                                          │
            │                                      ││                                                          │
            │                                      ││                                                          │
            ╰──────────────────────────────────────╯╰──────────────────────────────────────────────────────────╯
            ╭─ Find ───────────────────────────────────────────────────────────────────────────────────────────╮
            │ type to find a title                                                                             │
            ╰──────────────────────────────────────────────────────────────────────────────────────────────────╯
            ↑↓ title · tab Shows · enter play · ^F favourite · ^W watched · ^D ^U page · ^L who · ^O sign out
            """,
        )
        screen.press(.down)
        XCTAssertTrue(screen.frame.contains("│❯ ◐ Dune (2021)"), screen.frame)
        XCTAssertEqual(world.library.asked("details m2"), 0, "not before the selection has rested")
        await screen.untilShows("A young duke's son")
        await screen.untilShows("enter  Resume")
        XCTAssertTrue(screen.frame.contains("▓▓▓▓░░░░░░ 40% watched"), screen.frame)
        XCTAssertEqual(world.library.asked("details m2"), 1)
        screen.press(.end)
        await screen.untilShows("A detective and a thief")
        XCTAssertTrue(screen.frame.contains("✓ Watched"), screen.frame)
    }

    func testFavouriteGoesThroughThePresenter() async {
        let world = World(folder: folder, library: filledLibrary())
        let screen = await signedIn(world)
        await screen.untilShows("enter  Play")
        screen.press(.control("f"))
        await screen.until("the favourite is saved") { _ in
            world.library.asked("setFavorite m1 true") == 1
        }
        await screen.untilShows("★")
    }

    func testFindNarrowsTheList() async {
        let world = World(folder: folder, library: filledLibrary())
        let screen = await signedIn(world)
        await screen.untilShows("Heat (1995)")
        screen.type("du")
        await screen.untilShows("Movies · 1")
        XCTAssertTrue(screen.frame.contains("│❯ ◐ Dune (2021)"), screen.frame)
        XCTAssertFalse(screen.frame.contains("Arrival (2016)"), screen.frame)
        XCTAssertTrue(screen.frameShowingInverse.contains("│du[ ]"), screen.frameShowingInverse)
        await screen.untilShows("A young duke's son")
        screen.type("zzz")
        await screen.untilShows("Nothing matches “duzzz”.")
        screen.press(.escape)  // empties the find box; it does not quit
        await screen.untilShows("Movies · 3")
        XCTAssertNil(screen.exitCode)
    }

    func testTabGoesRoundTheLists() async {
        let world = World(folder: folder, library: filledLibrary())
        let screen = await signedIn(world)
        await screen.untilShows("Arrival (2016)")
        screen.press(.tab)
        await screen.untilShows("‹Shows›")
        await screen.untilShows("Severance (2022)")
        // The show's page beside the list still names its episodes.
        await screen.untilShows("Episodes · 2")
        XCTAssertTrue(screen.frame.contains("enter  Episodes"), screen.frame)
        screen.press(.tab)
        await screen.untilShows("‹Search›")
        screen.press(.tab)
        await screen.untilShows("‹Movies›")
        await screen.untilShows("Arrival (2016)")
        screen.press(.backTab)
        await screen.untilShows("‹Search›")
    }

    func testNarrowLayoutPutsTheListAboveTheTitle() async {
        let world = World(folder: folder, library: filledLibrary())
        let screen = await signedIn(world, columns: 40, rows: 30)
        await screen.untilShows("enter  Play")
        let lines = screen.frame.split(separator: "\n", omittingEmptySubsequences: false)
            .map(String.init)
        XCTAssertEqual(lines.count, 30)
        XCTAssertTrue(lines.allSatisfy { textWidth($0) <= 40 }, screen.frame)
        XCTAssertEqual(lines[1], "╭─ Movies · 3 ─────────────────────────╮")
        XCTAssertEqual(lines[2], "│❯   Arrival (2016)                    │")
        XCTAssertEqual(lines[11], "╭─ Arrival ────────────────────────────╮")
        XCTAssertTrue(
            screen.frame.contains("│ A linguist is asked to speak with    │"),
            screen.frame,
        )
        XCTAssertEqual(lines[26], "╭─ Find ───────────────────────────────╮")
        screen.resize(columns: 100, rows: 30)
        XCTAssertTrue(
            screen.frame.contains("╭─ Movies · 3 ─────────────────────────╮╭─ Arrival ─"),
            screen.frame,
        )
    }

    func testAnAccountWithAPinAsksForItMasked() async throws {
        let first = World(folder: folder, library: filledLibrary())
        let before = await signedIn(first)
        try await first.subAccounts.setPin("4821")
        before.close()

        // The command started again: someone with a PIN is not signed in on their own.
        let world = World(folder: folder, library: filledLibrary())
        let screen = world.open()
        await screen.untilShows("Who is watching?")
        XCTAssertTrue(screen.frame.contains("❯ Ana  Den · Jellyfin · PIN"), screen.frame)
        screen.press(.enter)
        await screen.untilShows("Enter Ana's PIN")
        screen.type("1111")
        XCTAssertTrue(screen.frame.contains("║ ••••"), screen.frame)
        XCTAssertFalse(screen.everythingShown.contains("1111"))
        screen.press(.enter)
        await screen.untilShows("That PIN isn't right. Try again.")
        XCTAssertNil(world.signIns.signedIn)
        screen.type("4821")
        XCTAssertFalse(screen.everythingShown.contains("4821"))
        screen.press(.enter)
        await screen.untilShows("‹Movies›")
        XCTAssertFalse(screen.everythingShown.contains("4821"))
        XCTAssertNotNil(world.signIns.signedIn)
    }

    func testATimedProfileIsListedAndRefused() async throws {
        let first = World(folder: folder, library: filledLibrary())
        let before = await signedIn(first)
        try await first.subAccounts.setPin("4821")
        _ = try await first.subAccounts.addSubAccount(
            name: "Sam",
            pin: "2468",
            maxAge: 8,
            look: .simple,
            timed: true,
        )
        before.close()

        let world = World(folder: folder, library: filledLibrary())
        let screen = world.open()
        await screen.untilShows("Who is watching?")
        XCTAssertTrue(
            screen.frame.contains("Sam  Simple · Timed · Up to age 8 · not in the terminal yet"),
            screen.frame,
        )
        screen.press(.down, .enter)
        await screen.untilShows("Timed profiles are not supported in the terminal yet.")
        await screen.advance(500)
        XCTAssertFalse(screen.frame.contains("PIN ═"), "no PIN is asked for")
        XCTAssertFalse(screen.frame.contains("Enter Sam"), screen.frame)
        XCTAssertNil(world.signIns.signedIn)
        XCTAssertTrue(screen.frame.contains("Who is watching?"), screen.frame)
    }

    func testAScreenTheTerminalDoesNotHaveIsANotice() async {
        let world = World(folder: folder)
        let notices = world.parts.notices
        let backStack = TerminalBackStack(first: Settings())
        let navigator = EntryNavigator(backStack, entry: backStack.top, notices: notices)
        navigator.push(Settings())
        XCTAssertEqual(notices.text, "Settings is not in the terminal yet.")
        XCTAssertEqual(backStack.entries.count, 1)
        navigator.goTo(Settings())
        XCTAssertEqual(backStack.entries.count, 1)
        XCTAssertEqual(
            noticeInsteadOf(ParentalControls()),
            "Parental controls is not in the terminal yet.",
        )
        // Started at such a key, the command says so and can be left; it does not crash.
        let parts = world.parts
        let screen = TerminalTest(columns: 60, rows: 10, fullscreen: true) {
            HourGlassTerminal(parts, startingAt: Settings())
        }
        XCTAssertTrue(
            screen.frame.contains("This screen is not in the terminal yet."),
            screen.frame,
        )
        XCTAssertNil(screen.exitCode)
        screen.press(.escape, .escape)
        XCTAssertEqual(screen.exitCode, 0)
    }

    func testSignOutGoesToTheAccounts() async {
        let world = World(folder: folder, library: filledLibrary())
        let screen = await signedIn(world)
        screen.press(.control("o"))
        await screen.untilShows("Who is watching?")
        XCTAssertNil(world.signIns.signedIn)
        XCTAssertTrue(screen.frame.contains("❯ Ana  Den · Jellyfin"), screen.frame)
    }
}
