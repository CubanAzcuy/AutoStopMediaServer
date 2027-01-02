import CoreOutsidePlayerApi
import XCTest

@testable import CoreOutsidePlayerMpv

/// What mpv is told so that it ends when the command that started it is gone, with no mpv.
final class MpvLifelineTests: XCTestCase {
    /// A starter that says nothing about a lifeline.
    private struct PlainStarter: PlayerProcesses {
        func start(program: String, arguments: [String], picture: PlayerPicture) throws
            -> any PlayerProcess
        {
            throw PlayerNotStarted(program: program)
        }
    }

    func testAFileForALifelineIsTheOneClientMpvIsHanded() {
        XCTAssertEqual(
            MpvLink.channelOptions(address: "/made-up/player", lifeline: .file(3)),
            ["--input-ipc-server=/made-up/player", "--input-ipc-client=fd://3"],
        )
        XCTAssertEqual(
            MpvLink.channelOptions(address: "/made-up/player", lifeline: .file(7)).last,
            "--input-ipc-client=fd://7",
        )
    }

    func testWithNoLifelineOrTheSystemsOwnMpvIsOnlyToldWhereToListen() {
        XCTAssertEqual(
            MpvLink.channelOptions(address: "/made-up/player", lifeline: .none),
            ["--input-ipc-server=/made-up/player"],
        )
        XCTAssertEqual(
            MpvLink.channelOptions(address: "/made-up/player", lifeline: .system),
            ["--input-ipc-server=/made-up/player"],
        )
    }

    func testAStarterThatSaysNothingHasNoLifeline() {
        XCTAssertEqual(PlainStarter().lifeline, PlayerLifeline.none)
    }
}
