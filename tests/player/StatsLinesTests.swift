import FeaturePlayerApi
import SdkApi
import XCTest

@testable import FeaturePlayerImpl

final class StatsLinesTests: XCTestCase {
    private let film = MediaVersion(
        id: "v1",
        name: "made up",
        container: "mkv",
        bitrateBps: 62_000_000,
        video: VideoTrack(
            id: "0",
            codec: "hevc",
            width: 3840,
            height: 2160,
            range: .hdr10,
            profile: "Main 10",
            bitDepth: 10,
            frameRate: 24000.0 / 1001,
        ),
        audio: [AudioTrack(id: "1", codec: "eac3", channels: 6, isDefault: true)],
    )

    private func facts(
        url: String = "https://media.example/m.m3u8?TranscodeReasons=ContainerNotSupported",
        steps: [String] = [],
    ) -> StatsFacts {
        StatsFacts(
            stream: PlaybackStream(
                method: .directStream,
                format: .hls,
                url: url,
                container: "mp4",
            ),
            version: film,
            audioId: "1",
            answerMs: 420,
            steps: steps,
        )
    }

    func testTheLinesFromGivenNumbers() {
        var stats = StreamStats(
            width: 3840,
            height: 2160,
            bitrate: 62_000_000,
            speed: 1.44,
            frames: 1200,
            droppedFrames: 5,
            loadedSeconds: 5.2,
        )
        stats.videoCodec = "hvc1.2.4.L153.B0"
        stats.audioCodec = "ec-3"
        stats.waitMs = 120
        stats.loadMs = 900
        stats.arrivalBitrate = 84_000_000
        stats.openRequests = 1
        stats.loadingMs = 300
        stats.firstPictureMs = 120
        stats.pauses = [
            StreamPause(
                atSeconds: 723,
                lengthMs: 1200,
                aheadBeforeSeconds: 0.4,
                waitedFor: .network,
            )
        ]
        var history = StatsHistory()
        var earlier = stats
        earlier.droppedFrames = 2
        earlier.loadedSeconds = 30
        history.add(earlier)
        history.add(stats)
        let lines = statsLines(
            facts(steps: ["Tried again after an error"]),
            stats: stats,
            history: history,
            screen: StatsScreen(width: 1280, height: 800, pixelRatio: 2),
        )
        XCTAssertEqual(
            lines,
            [
                "Playing: Repackaged for the container",
                "Buffer: 5.2 s ahead",
                "█▂",
                "Connection: 84.0 Mbps arriving, film 62.0 Mbps, server 1.4x",
                "Last segment: 120 ms waiting + 900 ms loading",
                "Open requests: 1",
                "Pauses: 1, 1.2 s in all",
                "  at 0:12:03: 1.2 s, 0.4 s ahead before, network",
                "File: mkv · hevc · Main 10 · 10-bit · HDR10 · 3840x2160 · 23.976 fps · 62.0 Mbps",
                "Sound: eac3 · 6 channels",
                "Received: 3840x2160 · hvc1.2.4.L153.B0, ec-3 · 62.0 Mbps · mp4 segments",
                "Shown at: 1280x720 · 2.0x pixels",
                "Frames: 5 of 1200 dropped, 3 in the last 10 s",
                "Start: server 420 ms, loading 300 ms, first picture 120 ms",
                "Tried again after an error",
            ],
        )
    }

    func testWhatIsNotKnownHasNoLine() {
        let bare = StatsFacts(stream: PlaybackStream(method: .directPlay, format: .file, url: ""))
        XCTAssertEqual(
            statsLines(bare, stats: nil, history: StatsHistory(), screen: nil),
            ["Playing: Direct"],
        )
        let some = statsLines(
            bare,
            stats: StreamStats(loadedSeconds: 3),
            history: StatsHistory(),
            screen: nil,
        )
        XCTAssertEqual(some, ["Playing: Direct", "Buffer: 3.0 s ahead"])
    }

    func testNothingPrivateIsInTheText() {
        let address = "https://media.example/v?api_key=made-up-token"
        var stream = PlaybackStream(
            method: .transcode,
            format: .hls,
            url: address,
            container: address,
        )
        stream.headers = ["Authorization": "made-up-token"]
        let version = MediaVersion(
            id: "v1",
            name: "/films/A Name.mkv",
            container: address,
            video: VideoTrack(id: "0", codec: address, profile: "/films/x"),
            audio: [AudioTrack(id: "1", title: "A Name", codec: address)],
        )
        var stats = StreamStats(width: 1280, height: 720)
        stats.videoCodec = address
        stats.audioCodec = "media.example/made-up-token"
        let text = statsLines(
            StatsFacts(stream: stream, version: version),
            stats: stats,
            history: StatsHistory(),
            screen: nil,
        )
        .joined(separator: "\n")
        for secret in ["media.example", "made-up-token", "A Name", "/films"] {
            XCTAssertFalse(text.contains(secret), text)
        }
    }
}
