import SdkApi
import SwiftMultiplatformHttp
import XCTest

@testable import SdkPlex

final class PlexPlaybackReportTest: XCTestCase {
    /// Every request is answered with an empty OK: nothing is sent.
    private let http = FakeHttp { _ in FakeHttp.Reply("") }

    func testStoppingAServerStreamStopsItsTranscode() async {
        await report(.progress, .transcode)
        await report(.stopped, .transcode)

        XCTAssertEqual(
            asked(),
            ["/:/timeline", "/video/:/transcode/universal/stop session=play-1", "/:/timeline"],
        )
    }

    func testADirectlyPlayedFileHasNoTranscodeToStop() async {
        await report(.stopped, .directPlay)

        XCTAssertEqual(asked(), ["/:/timeline"])
    }

    func testTheTimelineSaysWhereAndHow() async {
        await report(.progress, .directPlay, paused: true)

        XCTAssertEqual(
            http.requests.first?.url,
            "http://plex.example:32400/:/timeline?ratingKey=1&key=%2Flibrary%2Fmetadata%2F1&state=paused&time=60000&duration=5400000",
        )
    }

    /// The path of every request, with its `session` for the ones that stop a transcode.
    private func asked() -> [String] {
        http.requests.map { request in
            let path = pathOf(request.url)
            return path.hasSuffix("/stop")
                ? "\(path) \(request.url.split(separator: "?").last ?? "")" : path
        }
    }

    private func report(_ event: PlaybackEvent, _ method: PlayMethod, paused: Bool = false) async {
        let library = PlexLibraryApi(
            client: client(http),
            sessionProvider: { session },
            onUnauthorized: {},
        )
        let result = await library.reportPlayback(
            report: PlaybackReport(
                itemId: "1",
                event: event,
                position: .seconds(60),
                duration: .seconds(5400),
                paused: paused,
                stream: PlaybackStream(
                    method: method,
                    format: .hls,
                    url: "http://plex.example/stream",
                    playSessionId: "play-1",
                ),
                versionId: nil,
                audioId: nil,
                subtitleId: nil,
            )
        )
        XCTAssertNil(result.errorOrNil)
    }
}
