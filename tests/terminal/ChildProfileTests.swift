import DataAccountApi
import Foundation
import SdkApi
import SdkSession
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal
import XCTest

@testable import SharedApp

private let anasPin = "4821"
private let samsPin = "2468"

/// A profile under a person with an age limit and no time limit signs in here with its PIN. A timed
/// one is still refused.
@MainActor
final class ChildProfileTests: XCTestCase {
    private var folder = ""

    override func setUp() async throws { folder = newFolder() }
    override func tearDown() async throws { try? FileManager.default.removeItem(atPath: folder) }

    /// Ana signs in, sets her PIN and adds Sam; then the command is started again and shows the
    /// accounts.
    private func startedWithSam(look: SubAccountLook, timed: Bool = false, maxAge: Int? = 8)
        async throws -> (world: World, screen: TerminalTest)
    {
        let first = World(folder: folder, library: filledLibrary())
        let before = await first.signedIn()
        try await first.subAccounts.setPin(anasPin)
        _ = try await first.subAccounts.addSubAccount(
            name: "Sam",
            pin: samsPin,
            maxAge: maxAge,
            look: look,
            timed: timed,
        )
        before.close()

        let world = World(folder: folder, library: filledLibrary())
        let screen = world.open()
        // With a child profile saved nobody is signed in on their own.
        await screen.untilShows("Who is watching?")
        XCTAssertNil(world.signIns.signedIn)
        return (world, screen)
    }

    /// Sam's row, his PIN, and the list he lands on.
    private func signInAsSam(_ screen: TerminalTest) async {
        screen.press(.down, .enter)
        await screen.untilShows("Enter Sam's PIN")
        screen.type(samsPin)
        screen.press(.enter)
        await screen.untilShows("‹Movies›")
    }

    private func samIsSignedIn(_ world: World, file: StaticString = #filePath, line: UInt = #line) {
        guard case .subAccount(let session)? = world.signIns.signedIn?.active else {
            return XCTFail("Sam is not the one signed in", file: file, line: line)
        }
        XCTAssertEqual(session.subAccount.name, "Sam", file: file, line: line)
    }

    func testAChildProfileAsksForItsOwnPinAndSignsInWithItsAgeLimit() async throws {
        let (world, screen) = try await startedWithSam(look: .full)
        XCTAssertTrue(screen.frame.contains("Sam  Full app · Up to age 8 · PIN"), screen.frame)
        XCTAssertFalse(screen.frame.contains("not in the terminal yet"), screen.frame)
        screen.press(.down, .enter)
        await screen.untilShows("Enter Sam's PIN")

        // The owner's PIN is not Sam's.
        screen.type(anasPin)
        screen.press(.enter)
        await screen.untilShows("That PIN isn't right. Try again.")
        XCTAssertNil(world.signIns.signedIn)

        screen.type(samsPin)
        XCTAssertFalse(screen.everythingShown.contains(samsPin))
        screen.press(.enter)
        await screen.untilShows("‹Movies›")
        await screen.untilShows("Sam · Den")
        XCTAssertFalse(screen.everythingShown.contains(samsPin))

        // The session is Sam's, with his limit: the library and the server's lists are made from
        // it.
        samIsSignedIn(world)
        let active = world.signIns.signedIn?.active
        XCTAssertEqual(active?.ageLimit, 8)
        XCTAssertNil(active?.timeAllowance)
        XCTAssertEqual(active?.accountId.hasPrefix("sub:"), true)

        // The full look has the tabs.
        screen.press(.tab)
        await screen.untilShows("‹Shows›")
    }

    func testFromAChildProfileTheOwnerNeedsTheOwnersPin() async throws {
        let (world, screen) = try await startedWithSam(look: .full)
        await signInAsSam(screen)

        screen.press(.control("l"))
        await screen.untilShows("Who is watching?")
        XCTAssertTrue(
            screen.frame.contains("Sam  Full app · Up to age 8 · signed in · PIN"),
            screen.frame,
        )
        // Ana's row is the first.
        screen.press(.enter)
        await screen.untilShows("Enter Ana's PIN")
        screen.type(samsPin)
        screen.press(.enter)
        await screen.untilShows("That PIN isn't right. Try again.")
        samIsSignedIn(world)
    }

    func testFromAChildProfileAddingAServerNeedsAParentsPin() async throws {
        let (world, screen) = try await startedWithSam(look: .full)
        await signInAsSam(screen)

        screen.press(.control("l"))
        await screen.untilShows("Who is watching?")
        // Add a server is the last row, under Ana and Sam.
        screen.press(.down, .down, .enter)
        await screen.untilShows("A parent's PIN")
        screen.type(samsPin)
        screen.press(.enter)
        await screen.untilShows("That PIN isn't right. Try again.")
        XCTAssertFalse(screen.frame.contains("Which kind of server?"), screen.frame)
        samIsSignedIn(world)
    }

    func testAProfileWithTheSimpleLookHasTheOneList() async throws {
        let (world, screen) = try await startedWithSam(look: .simple)
        XCTAssertTrue(screen.frame.contains("Sam  Simple · Up to age 8 · PIN"), screen.frame)
        await signInAsSam(screen)
        samIsSignedIn(world)
        await screen.untilShows("Arrival (2016)")
        // The app gives this look Home only: no other tab is named, and Tab goes nowhere.
        XCTAssertFalse(screen.frame.contains("Shows"), screen.frame)
        XCTAssertFalse(screen.frame.contains("Search"), screen.frame)
        screen.press(.tab)
        await screen.advance(500)
        XCTAssertTrue(screen.frame.contains("‹Movies›"), screen.frame)
        XCTAssertFalse(screen.frame.contains("‹Shows›"), screen.frame)
        // Signing out works as for anyone.
        screen.press(.control("o"))
        await screen.untilShows("Who is watching?")
        XCTAssertNil(world.signIns.signedIn)
    }

    func testATimedProfileIsRefusedAlsoWithNoAgeLimit() async throws {
        let (world, screen) = try await startedWithSam(look: .full, timed: true, maxAge: nil)
        XCTAssertTrue(
            screen.frame.contains("Sam  Full app · Timed · All ages · not in the terminal yet"),
            screen.frame,
        )
        screen.press(.down, .enter)
        await screen.untilShows("Timed profiles are not supported in the terminal yet.")
        await screen.advance(500)
        XCTAssertFalse(screen.frame.contains("Enter Sam"), screen.frame)
        XCTAssertFalse(screen.frame.contains("How long can"), screen.frame)
        XCTAssertNil(world.signIns.signedIn)
        XCTAssertTrue(screen.frame.contains("Who is watching?"), screen.frame)
    }
}
