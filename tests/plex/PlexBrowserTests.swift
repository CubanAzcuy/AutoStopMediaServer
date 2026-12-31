import SdkApi
@testable import SdkPlex
import XCTest

final class PlexBrowserTests: XCTestCase {
    private let chrome = PlexBrowser(name: "Chrome") { container, video, audio in
        container == "mp4" && video == "h264" && (audio == nil || audio == "aac")
    }

    func testAFileTheBrowserPlaysComesFirst() async throws {
        let streams = try await streams(container: "mp4", video: "h264", audio: ["aac", "ac3"])
        XCTAssertEqual(streams.map(\.method), [.directPlay, .transcode])
    }

    func testPlexsStreamComesFirstForAFileTheBrowserCantPlay() async throws {
        for (container, video, audio) in [("mkv", "h264", "aac"), ("mp4", "hevc", "aac"), ("mp4", "h264", "dca")] {
            let streams = try await streams(container: container, video: video, audio: [audio])
            XCTAssertEqual(streams.map(\.method), [.transcode, .directPlay], "\(container) \(video) \(audio)")
        }
    }

    func testAnotherSoundTrackIsPlexsToSend() async throws {
        let streams = try await streams(container: "mp4", video: "h264", audio: ["aac", "aac"], audioId: "3")
        XCTAssertEqual(streams.map(\.method), [.transcode, .directPlay])
        XCTAssertTrue(streams[0].url.contains("audioStreamID=3"))
        let first = try await self.streams(container: "mp4", video: "h264", audio: ["aac", "aac"], audioId: "2")
        XCTAssertEqual(first.map(\.method), [.directPlay, .transcode])
    }

    func testPlexIsToldWhichBrowserItIsOnlyInOne() async throws {
        let inBrowser = try await streams(container: "mkv", video: "hevc", audio: ["aac"])
        XCTAssertEqual(inBrowser[0].headers["X-Plex-Platform"], "Chrome")
        let elsewhere = try await streams(container: "mkv", video: "hevc", audio: ["aac"], browser: nil)
        XCTAssertEqual(elsewhere.map(\.method), [.directPlay, .transcode])
        XCTAssertEqual(elsewhere[1].headers["X-Plex-Platform"], "Android TV")
    }

    /// Stream ids: the video is 1, the sound tracks 2, 3…
    private func streams(container: String, video: String, audio: [String], audioId: String? = nil,
                         browser: PlexBrowser?) async throws -> [PlaybackStream] {
        let sound = audio.enumerated().map { "{\"id\": \($0.offset + 2), \"streamType\": 2, \"codec\": \"\($0.element)\"}" }
        let all = (["{\"id\": 1, \"streamType\": 1, \"codec\": \"\(video)\"}"] + sound).joined(separator: ", ")
        let item = """
        {"MediaContainer": {"Metadata": [{"ratingKey": "9", "type": "movie", "title": "Paper Lantern",
          "Media": [{"id": 5, "container": "\(container)", "Part": [{"key": "/library/parts/6/file", "Stream": [\(all)]}]}]}]}}
        """
        let http = fakePlex(["/library/metadata/9": FakeHttp.Reply(item)])
        let api = PlexLibraryApi(client: client(http), sessionProvider: { session }, onUnauthorized: {}, browser: { browser })
        return try XCTUnwrap(await api.possibleStreams(itemId: "9", versionId: "5", audioId: audioId, subtitleId: nil).contentOrNil)
    }

    private func streams(container: String, video: String, audio: [String], audioId: String? = nil) async throws -> [PlaybackStream] {
        try await streams(container: container, video: video, audio: audio, audioId: audioId, browser: chrome)
    }
}
