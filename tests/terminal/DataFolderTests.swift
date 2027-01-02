import CoreHostApi
import CoreHostImpl
import CoreStorageImpl
import Foundation
import XCTest

@testable import SharedApp

/// The terminal keeps its own data: the desktop app's folder is never chosen, made or written to.
@MainActor
final class DataFolderTests: XCTestCase {
    private var home = ""

    override func setUp() async throws { home = newFolder() }
    override func tearDown() async throws { try? FileManager.default.removeItem(atPath: home) }

    func testTheUsualFolderIsTheTerminalsOwn() throws {
        let folders = FakeFolders(home: home)
        let chosen = try TerminalData.use(nil, folders: folders)
        XCTAssertEqual(chosen.path, home + "/Application Support/gives.robert.hourglass.terminal")
        XCTAssertEqual(
            TerminalData.databaseFile.path,
            home + "/Application Support/gives.robert.hourglass.terminal/hourglass.sqlite",
        )
        XCTAssertNotEqual(TerminalData.appName, DatabaseFile.appName)
    }

    func testTheDesktopAppsFolderIsRefusedAlsoWhenAskedFor() {
        let folders = FakeFolders(home: home)
        let desktop = folders.folder(appName: DatabaseFile.appName)
        for asked in [
            desktop, desktop + "/", desktop + "/inside",
            home + "/Application Support/other/../gives.robert.hourglass",
        ] {
            XCTAssertThrowsError(try TerminalData.use(asked, folders: folders), asked) { error in
                guard case DataFolderChoice.Refused.desktopAppFolder = error else {
                    return XCTFail("\(error)")
                }
            }
        }
        XCTAssertFalse(
            FileManager.default.fileExists(atPath: desktop),
            "refusing does not make it either",
        )
    }

    func testAWholeSignInWritesOnlyToTheChosenFolder() async throws {
        let folders = FakeFolders(home: home)
        // The desktop app's folder as it would be found: a database with something in it.
        let desktop = folders.folder(appName: DatabaseFile.appName)
        try FileManager.default.createDirectory(atPath: desktop, withIntermediateDirectories: true)
        let desktopDatabase = desktop + "/" + DatabaseFile.fileName
        try Data("the desktop app's own".utf8).write(to: URL(fileURLWithPath: desktopDatabase))
        let before =
            try FileManager.default.attributesOfItem(atPath: desktopDatabase)[.modificationDate]
            as? Date

        let chosen = try TerminalData.use(nil, folders: folders)
        let world = World(folder: chosen.path, library: filledLibrary())
        let screen = world.open()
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
        await screen.untilShows("Arrival (2016)")

        XCTAssertTrue(FileManager.default.fileExists(atPath: chosen.path + "/hourglass.sqlite"))
        XCTAssertEqual(
            try FileManager.default.contentsOfDirectory(atPath: desktop),
            [DatabaseFile.fileName],
            "nothing was added beside it",
        )
        XCTAssertEqual(
            try Data(contentsOf: URL(fileURLWithPath: desktopDatabase)),
            Data("the desktop app's own".utf8),
        )
        XCTAssertEqual(
            try FileManager.default.attributesOfItem(atPath: desktopDatabase)[.modificationDate]
                as? Date,
            before,
        )
        let permissions =
            try FileManager.default.attributesOfItem(atPath: chosen.path)[.posixPermissions] as? Int
        XCTAssertEqual(permissions, 0o700, "the folder with the tokens is its owner's only")
    }

    func testThisComputersFoldersKeepTheTwoApart() {
        let folders = SystemDataFolders(environment: [:], home: "/home/someone")
        let terminal = folders.folder(appName: TerminalData.appName)
        let desktop = folders.folder(appName: DatabaseFile.appName)
        XCTAssertTrue(terminal.hasSuffix("gives.robert.hourglass.terminal"), terminal)
        XCTAssertTrue(desktop.hasSuffix("gives.robert.hourglass"), desktop)
        XCTAssertFalse(terminal.hasPrefix(desktop + "/"))
    }
}
