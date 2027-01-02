import CoreStorageApi
import CoreStorageImpl
import DataAccountApi
import DataAccountImpl
import FeatureAccountsImpl
import Foundation
import SafeDI
import SdkApi
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal
import XCTest

@testable import SharedApp

private let rightPin = "4821"
private let anasTries = AccountKey(baseUrl: denAddress, accountId: "user-1")
private let den = SavedServer(
    baseUrl: denAddress,
    kind: .jellyfin,
    name: "Den",
    addedAtMillis: 0,
    lastUsedAtMillis: 0,
)
private let savedAna = SavedUser(
    baseUrl: denAddress,
    userId: "user-1",
    userName: "Ana",
    imageUrl: nil,
    accessToken: "token-made-up",
    lastUsedAtMillis: 0,
)

/// The time of day, which goes on while the command is stopped. A test moves it.
private final class Day: @unchecked Sendable {
    private let lock = NSLock()
    private var now: Int64 = 1_700_000_000_000

    var millis: Int64 { lock.withLock { now } }
    func pass(_ time: Duration) { lock.withLock { now += time.components.seconds * 1000 } }
    func set(_ millis: Int64) { lock.withLock { now = millis } }
}

/// One run of the command: its time since the start begins at nothing, as a started program's does.
private struct RunClock: AccountClock {
    let day: Day
    let startedAt: Int64

    init(_ day: Day) {
        self.day = day
        startedAt = day.millis
    }

    func nowMillis() -> Int64 { day.millis }
    func uptime() -> Duration { .milliseconds(day.millis - startedAt) }
}

/// Accounts that only check Ana's PIN, counting with the app's own `PinAttempts`.
private struct OnePinAccounts: AccountRepository {
    let attempts: PinAttempts

    func accounts() async throws -> [ServerAccounts] { [] }

    func signIn(
        server: SavedServer,
        user: SavedUser,
        subAccount: SubAccount?,
        pin: String?,
        allowance: Duration?,
    ) async throws -> SignInResult {
        guard let pin else { return .pinNeeded }
        switch attempts.attempt(anasTries, matches: { pin == rightPin }) {
            case .right: return .signedIn
            case .wrong: return .wrongPin
            case .locked(let wait): return .lockedOut(wait: wait)
        }
    }

    func checkParentPin(_ pin: String?, signingInAs: SavedUser?) async throws -> ParentPinCheck {
        .passed
    }
}

/// The wrong PIN tries are kept in the terminal's own folder, so that starting the command again
/// does not start the count again.
@MainActor
final class PinTriesTests: XCTestCase {
    private var folder = ""
    private let day = Day()

    override func setUp() async throws { folder = newFolder() }
    override func tearDown() async throws { try? FileManager.default.removeItem(atPath: folder) }

    /// The command started (again): new counting in memory, over what the folder has.
    private func started() -> PinTriesKept {
        let day = day
        let attempts = PinAttempts(accountClock: RunClock(day))
        return PinTriesKept(
            OnePinAccounts(attempts: attempts),
            attempts: attempts,
            file: PinTriesFile(folder: folder, nowMillis: { day.millis }),
        )
    }

    private func tried(_ pin: String, _ accounts: PinTriesKept) async throws -> SignInResult {
        try await accounts.signIn(
            server: den,
            user: savedAna,
            subAccount: nil,
            pin: pin,
            allowance: nil,
        )
    }

    func testTheCountGoesOnWhereTheLastRunLeftIt() async throws {
        let first = started()
        for _ in 1...4 {
            let result = try await tried("1111", first)
            XCTAssertEqual(result, .wrongPin)
        }
        // Started again: the fifth wrong try in a row locks, as it would have without the restart.
        let second = started()
        let fifth = try await tried("1111", second)
        XCTAssertEqual(fifth, .lockedOut(wait: .seconds(30)))
    }

    func testALockOutIsWaitedOutAlsoWhileTheCommandIsStopped() async throws {
        let first = started()
        for _ in 1...5 { _ = try await tried("1111", first) }
        day.pass(.seconds(10))

        // Started again inside the wait: also the right PIN is not taken, for what is left of it.
        let second = started()
        let early = try await tried(rightPin, second)
        XCTAssertEqual(early, .lockedOut(wait: .seconds(20)))

        // Stopped until the wait is over: the PIN is taken, and the count still stands for the next
        // wrong ones.
        day.pass(.seconds(21))
        let third = started()
        let wrongAgain = try await tried("1111", third)
        XCTAssertEqual(wrongAgain, .wrongPin)
        let fourth = started()
        let right = try await tried(rightPin, fourth)
        XCTAssertEqual(right, .signedIn)
    }

    func testTheNextLockOutIsTwiceAsLongAfterARestart() async throws {
        let first = started()
        for _ in 1...5 { _ = try await tried("1111", first) }
        day.pass(.seconds(31))
        let second = started()
        for _ in 6...9 {
            let result = try await tried("1111", second)
            XCTAssertEqual(result, .wrongPin)
        }
        let third = started()
        let tenth = try await tried("1111", third)
        XCTAssertEqual(tenth, .lockedOut(wait: .seconds(60)))
    }

    func testARightPinStartsOverAndTheFileGoes() async throws {
        let path = folder + "/" + PinTriesFile.fileName
        let first = started()
        XCTAssertFalse(
            FileManager.default.fileExists(atPath: path),
            "nothing is written before a PIN is tried",
        )
        _ = try await tried("1111", first)
        XCTAssertTrue(FileManager.default.fileExists(atPath: path))
        let right = try await tried(rightPin, first)
        XCTAssertEqual(right, .signedIn)
        XCTAssertFalse(FileManager.default.fileExists(atPath: path))
        let second = started()
        for _ in 1...4 {
            let result = try await tried("1111", second)
            XCTAssertEqual(result, .wrongPin)
        }
    }

    func testTheFileIsTheOwnersAndHasNoPinInIt() async throws {
        let path = folder + "/" + PinTriesFile.fileName
        let first = started()
        _ = try await tried("1111", first)
        _ = try await tried("2222", first)
        let written = try String(contentsOfFile: path, encoding: .utf8)
        XCTAssertFalse(written.contains("1111"), written)
        XCTAssertFalse(written.contains("2222"), written)
        XCTAssertFalse(written.contains(rightPin), written)
        XCTAssertTrue(written.contains("\"count\":2"), written)
        #if !os(Windows)
        let permissions =
            try FileManager.default.attributesOfItem(atPath: path)[.posixPermissions] as? Int
        XCTAssertEqual(permissions, 0o600)
        #endif
        // Only the terminal's folder is written to.
        XCTAssertEqual(
            try FileManager.default.contentsOfDirectory(atPath: folder),
            [PinTriesFile.fileName],
        )
    }

    func testAClockSetBackOrAFileChangedByHandLocksNoLongerThanTheLongestWait() async throws {
        let first = started()
        for _ in 1...5 { _ = try await tried("1111", first) }
        // The clock is set back a year: the saved end of the wait is then far away.
        day.set(day.millis - 365 * 24 * 3_600_000)
        let second = started()
        guard case .lockedOut(let wait) = try await tried(rightPin, second) else {
            return XCTFail("the wait still holds")
        }
        XCTAssertEqual(wait, .seconds(15 * 60))

        // A count no counting gets to, and no end of the wait: the next wrong try is counted
        // without overflowing.
        let path = folder + "/" + PinTriesFile.fileName
        let byHand = #"[{"baseUrl":"\#(denAddress)","accountId":"user-1","count":\#(Int.max)}]"#
        try byHand.write(toFile: path, atomically: true, encoding: .utf8)
        let third = started()
        let next = try await tried("1111", third)
        XCTAssertNotEqual(next, .signedIn)
    }

    func testAFileThatCannotBeReadStartsTheCountOver() async throws {
        try "not what was written"
            .write(toFile: folder + "/" + PinTriesFile.fileName, atomically: true, encoding: .utf8)
        let first = started()
        let result = try await tried("1111", first)
        XCTAssertEqual(result, .wrongPin)
    }

    // MARK: The whole app, with its real stores

    /// One start of the command: what is behind it, its screen and its saved tries.
    private struct Started {
        let world: World
        let screen: TerminalTest
        let file: PinTriesFile
    }

    /// The command started over `folder`: the app as the tests have it, with its accounts kept as
    /// the terminal's wiring keeps them.
    private func commandStarted() -> Started {
        let world = World(folder: folder, library: filledLibrary())
        let database = StorageDatabase(
            databaseFile: DatabaseFile(path: folder + "/" + DatabaseFile.fileName)
        )
        let clock = SystemAccountClock()
        let attempts = PinAttempts(accountClock: clock)
        let signIns = world.signIns
        let file = PinTriesFile(folder: folder)
        let repository = DefaultAccountRepository(
            serverStore: SqlServerStore(storageDatabase: database),
            accountLockStore: SqlAccountLockStore(storageDatabase: database),
            signInManager: signIns,
            pinAttempts: attempts,
            accountClock: clock,
        )
        let accounts = PinTriesKept(repository, attempts: attempts, file: file)
        var parts = world.parts
        parts.accounts = Instantiator {
            AccountsPresenter(accountRepository: accounts, signInManager: signIns)
        }
        let wired = parts
        return Started(
            world: world,
            screen: TerminalTest(columns: 100, rows: 24, fullscreen: true) {
                HourGlassTerminal(wired)
            },
            file: file,
        )
    }

    /// Types a wrong PIN into the PIN box until the saved tries are `count`. A PIN sent while the
    /// one before is still being answered is not taken, so it is typed again.
    private func wrongPin(
        _ screen: TerminalTest,
        tries count: Int,
        in file: PinTriesFile,
        line: UInt = #line,
    ) async {
        for _ in 0..<3 {
            screen.type("1111")
            screen.press(.enter)
            for _ in 0..<200 {
                if file.read().first?.count == count { return }
                await screen.advance(50)
                try? await Task.sleep(for: .milliseconds(5))
            }
        }
        XCTFail("The saved tries never were \(count). On screen:\n\(screen.frame)", line: line)
    }

    func testWrongTriesAtThePinBoxOutliveTheCommand() async throws {
        let before = World(folder: folder, library: filledLibrary())
        let signedIn = await before.signedIn()
        try await before.subAccounts.setPin(rightPin)
        signedIn.close()

        // Four wrong tries, and the command is stopped.
        let first = commandStarted()
        await first.screen.untilShows("Who is watching?")
        first.screen.press(.enter)
        await first.screen.untilShows("Enter Ana's PIN")
        for count in 1...4 { await wrongPin(first.screen, tries: count, in: first.file) }
        XCTAssertFalse(first.screen.frame.contains("Too many tries"), first.screen.frame)
        first.screen.close()

        // Started again: one more wrong try is the fifth.
        let second = commandStarted()
        await second.screen.untilShows("Who is watching?")
        second.screen.press(.enter)
        await second.screen.untilShows("Enter Ana's PIN")
        await wrongPin(second.screen, tries: 5, in: second.file)
        await second.screen.untilShows("Too many tries. Wait 30 seconds.")
        second.screen.close()

        // Started once more: the wait holds, also for the right PIN.
        let third = commandStarted()
        await third.screen.untilShows("Who is watching?")
        third.screen.press(.enter)
        await third.screen.untilShows("Enter Ana's PIN")
        third.screen.type(rightPin)
        third.screen.press(.enter)
        await third.screen.untilShows("Too many tries. Wait")
        XCTAssertNil(third.world.signIns.signedIn)
        XCTAssertFalse(third.screen.everythingShown.contains(rightPin))
    }
}
