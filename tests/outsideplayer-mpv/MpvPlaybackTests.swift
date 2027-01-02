import FeaturePlayerApi
import XCTest

@testable import CoreOutsidePlayerMpv

/// The rules of driving mpv, with no mpv and no channel: commands out, what mpv says in.
final class MpvPlaybackTests: XCTestCase {
    private func source(
        start: Int64 = 0,
        headers: [String: String] = ["Authorization": "made-up", "X-Other": "two"],
        subtitle: SidecarSubtitle? = nil,
    ) -> VideoSource {
        VideoSource(
            url: "http://media.example/video",
            headers: headers,
            startPositionMs: start,
            title: "A Film",
            isHls: false,
            subtitle: subtitle,
        )
    }

    private func words(_ commands: [MpvCommand]) -> [[MpvArgument]] { commands.map(\.arguments) }

    /// mpv answers the load and reads the file.
    private func load(_ playback: inout MpvPlayback, _ commands: [MpvCommand], entry: Int = 1)
        -> [MpvCommand]
    {
        let load = commands.last { $0.name == "loadfile" }!
        var next = playback.take(.reply(id: load.id, error: nil, entry: entry))
        next += playback.take(.event("start-file", entry: entry, reason: nil, error: nil))
        next += playback.take(.event("file-loaded", entry: nil, reason: nil, error: nil))
        return next
    }

    func testOpenSetsTheHeadersTheStartAndLoadsLast() {
        var playback = MpvPlayback()
        XCTAssertEqual(playback.status, .idle)
        let commands = playback.open(source(start: 12_500))
        XCTAssertEqual(
            words(commands),
            [
                [
                    .text("set_property"), .text("http-header-fields"),
                    .list(["Authorization: made-up", "X-Other: two"]),
                ],
                [.text("set_property"), .text("start"), .text("12.5")],
                [.text("set_property"), .text("force-media-title"), .text("A Film")],
                [.text("set_property"), .text("aid"), .text("auto")],
                [.text("set_property"), .text("sid"), .text("no")],
                [.text("set_property"), .text("pause"), .flag(false)],
                [.text("loadfile"), .text("http://media.example/video"), .text("replace")],
            ],
        )
        XCTAssertEqual(
            Set(commands.map(\.id)).count,
            commands.count,
            "each answer can be told from the others",
        )
        XCTAssertEqual(playback.status, .buffering)
        XCTAssertEqual(
            playback.positionMs,
            12_500,
            "before it is ready: where it was asked to start",
        )
        XCTAssertTrue(playback.playWhenReady)
    }

    func testAHeaderCannotSmuggleInAnother() {
        var playback = MpvPlayback()
        let commands = playback.open(source(headers: ["X-One": "a\r\nX-Two: b"]))
        XCTAssertEqual(commands[0].arguments.last, .list(["X-One: aX-Two: b"]))
    }

    func testACommandIsOneLineOfJson() {
        var playback = MpvPlayback()
        let line = playback.open(source(headers: ["A": "say \"hi\"\tnow"]))[0].line
        XCTAssertFalse(line.contains("\n"))
        XCTAssertEqual(
            line,
            #"{"command":["set_property","http-header-fields","#
                + #"["A: say \"hi\"\tnow"]],"request_id":1}"#,
        )
    }

    func testPlayingPausedSeekingAndTheEnd() {
        var playback = MpvPlayback()
        let opened = playback.open(source())
        XCTAssertEqual(load(&playback, opened), [])
        XCTAssertEqual(playback.status, .playing)
        _ = playback.take(.property("duration", .number(100)))
        _ = playback.take(.property("time-pos", .number(41.5)))
        XCTAssertEqual(playback.positionMs, 41_500)
        XCTAssertEqual(playback.durationMs, 100_000)

        XCTAssertEqual(
            words(playback.pause()),
            [[.text("set_property"), .text("pause"), .flag(true)]],
        )
        XCTAssertFalse(playback.playWhenReady)
        _ = playback.take(.property("pause", .flag(true)))
        XCTAssertEqual(playback.status, .paused)

        XCTAssertEqual(
            words(playback.seek(toMs: 70_000, exact: false)),
            [[.text("seek"), .number(70), .text("absolute+keyframes")]],
        )
        XCTAssertEqual(playback.status, .buffering)
        XCTAssertEqual(playback.positionMs, 70_000, "while it seeks: where it is going")
        _ = playback.take(.property("time-pos", .number(69.8)))
        _ = playback.take(.event("playback-restart", entry: nil, reason: nil, error: nil))
        XCTAssertEqual(playback.status, .paused)
        XCTAssertEqual(playback.positionMs, 69_800)

        // The viewer presses play in mpv's own window.
        _ = playback.take(.property("pause", .flag(false)))
        XCTAssertEqual(playback.status, .playing)
        XCTAssertTrue(playback.playWhenReady)

        _ = playback.take(.property("pause", .flag(true)))
        _ = playback.take(.property("eof-reached", .flag(true)))
        XCTAssertEqual(playback.status, .ended)
        XCTAssertEqual(playback.positionMs, 100_000)
        // Sought back after the end, it is no longer at the end.
        _ = playback.seek(toMs: 0, exact: true)
        XCTAssertNotEqual(playback.status, .ended)
    }

    /// The file read, paused at `seconds`.
    private func paused(at seconds: Double) -> MpvPlayback {
        var playback = MpvPlayback()
        let opened = playback.open(source())
        _ = load(&playback, opened)
        _ = playback.take(.property("duration", .number(7000)))
        _ = playback.take(.property("time-pos", .number(seconds)))
        _ = playback.pause()
        _ = playback.take(.property("pause", .flag(true)))
        return playback
    }

    /// What mpv 0.42 writes for a seek, asked by whoever asked for it.
    private func seeked(_ playback: inout MpvPlayback, to seconds: Double) {
        _ = playback.take(.event("seek", entry: nil, reason: nil, error: nil))
        _ = playback.take(.property("time-pos", .number(seconds)))
        _ = playback.take(.event("playback-restart", entry: nil, reason: nil, error: nil))
        _ = playback.take(.property("time-pos", .number(seconds + 0.006)))
    }

    func testASeekMadeInMpvWhilePausedIsWhereItIs() {
        var playback = paused(at: 581)
        seeked(&playback, to: 465)
        XCTAssertEqual(playback.positionMs, 465_006)
        XCTAssertEqual(playback.status, .paused)
        // Quitting changes nothing about where it stopped.
        _ = playback.quit()
        _ = playback.take(.property("time-pos", .none))
        XCTAssertEqual(playback.positionMs, 465_006)
    }

    func testASeekFromMpvsBarWhilePlayingIsWhereItIs() {
        var playback = paused(at: 581)
        _ = playback.take(.property("pause", .flag(false)))
        seeked(&playback, to: 3000)
        XCTAssertEqual(playback.positionMs, 3_000_006)
        XCTAssertEqual(playback.status, .playing)
    }

    func testASeekMpvRefusesIsNotWhereItIs() {
        var playback = paused(at: 581)
        let seek = playback.seek(toMs: 900_000, exact: true)[0]
        _ = playback.take(.reply(id: seek.id, error: "error running command", entry: nil))
        XCTAssertEqual(playback.positionMs, 581_000, "it stayed where it was")
        XCTAssertEqual(playback.status, .paused)
        seeked(&playback, to: 465)
        XCTAssertEqual(playback.positionMs, 465_006)
    }

    func testASeekBeforeTheFileIsReadWaitsForIt() {
        var playback = MpvPlayback()
        let opened = playback.open(source())
        XCTAssertEqual(playback.seek(toMs: 30_000, exact: true), [])
        XCTAssertEqual(playback.positionMs, 30_000)
        XCTAssertEqual(
            words(load(&playback, opened)),
            [[.text("seek"), .number(30), .text("absolute+exact")]],
        )
    }

    func testASubtitleFileIsAddedOnceTheFileIsRead() {
        var playback = MpvPlayback()
        let subtitle = SidecarSubtitle(
            id: "sidecar-7",
            url: "http://media.example/subtitles/7",
            mimeType: "application/x-subrip",
            language: "en",
            label: "English",
        )
        let opened = playback.open(source(subtitle: subtitle))
        XCTAssertEqual(
            words(load(&playback, opened)),
            [
                [
                    .text("sub-add"), .text("http://media.example/subtitles/7"), .text("auto"),
                    .text("sidecar-7"), .text("en"),
                ]
            ],
        )
    }

    func testAFileThatFailsAndOneOfBeforeThatEnds() {
        var playback = MpvPlayback()
        let first = playback.open(source())
        _ = load(&playback, first, entry: 1)
        let second = playback.open(source())
        // The first file ending as the second takes its place is not the second failing.
        _ = playback.take(.event("end-file", entry: 1, reason: "error", error: "ignored"))
        _ = playback.take(.reply(id: second.last!.id, error: nil, entry: 2))
        _ = playback.take(.event("end-file", entry: 1, reason: "stop", error: nil))
        XCTAssertEqual(playback.status, .buffering)
        _ = playback.take(.event("start-file", entry: 2, reason: nil, error: nil))
        _ = playback.take(.event("end-file", entry: 2, reason: "error", error: "loading failed"))
        XCTAssertEqual(playback.status, .failed("loading failed"))
        // Opening again starts clean.
        _ = playback.open(source())
        XCTAssertEqual(playback.status, .buffering)
    }

    func testTracksAndPickingThem() {
        var playback = MpvPlayback()
        let opened = playback.open(source())
        _ = load(&playback, opened)
        let line =
            #"{"event":"property-change","id":6,"name":"track-list","#
            + #""data":[{"id":1,"type":"video","codec":"hevc","selected":true},"#
            + #"{"id":2,"type":"audio","lang":"jpn","title":"Commentary","#
            + #""codec":"dts","demux-channel-count":6,"selected":false,"#
            + #""default":true,"ff-index":3},"#
            + #"{"id":1,"type":"sub","lang":"eng","codec":"subrip","selected":true,"#
            + #""forced":true,"external":true}]}"#
        _ = playback.take(mpvMessage(line)!)
        XCTAssertEqual(
            playback.tracks,
            [
                VideoEngineTrack(
                    id: "1",
                    kind: .video,
                    label: "Track 1",
                    isSelected: true,
                    codec: "hevc",
                ),
                VideoEngineTrack(
                    id: "2",
                    kind: .audio,
                    label: "Commentary",
                    isSelected: false,
                    language: "jpn",
                    codec: "dts",
                    channels: 6,
                    isDefault: true,
                    fileID: "3",
                ),
                VideoEngineTrack(
                    id: "1",
                    kind: .subtitle,
                    label: "eng",
                    isSelected: true,
                    language: "eng",
                    codec: "subrip",
                    isForced: true,
                    isExternal: true,
                ),
            ],
        )
        XCTAssertEqual(
            words(playback.selectAudio("2")),
            [[.text("set_property"), .text("aid"), .whole(2)]],
        )
        XCTAssertEqual(
            words(playback.selectSubtitle(nil)),
            [[.text("set_property"), .text("sid"), .text("no")]],
        )
        XCTAssertEqual(
            words(playback.selectSubtitle("1")),
            [[.text("set_property"), .text("sid"), .whole(1)]],
        )
    }

    func testWhatMpvWritesIsRead() {
        XCTAssertEqual(
            mpvMessage(#"{"request_id":7,"error":"success","data":{"playlist_entry_id":3}}"#),
            .reply(id: 7, error: nil, entry: 3),
        )
        XCTAssertEqual(
            mpvMessage(#"{"request_id":8,"error":"property not found"}"#),
            .reply(id: 8, error: "property not found", entry: nil),
        )
        XCTAssertEqual(
            mpvMessage(
                #"{"event":"end-file","reason":"error","playlist_entry_id":2,"#
                    + #""file_error":"loading failed"}"#
            ),
            .event("end-file", entry: 2, reason: "error", error: "loading failed"),
        )
        XCTAssertEqual(
            mpvMessage(#"{"event":"property-change","id":1,"name":"pause","data":true}"#),
            .property("pause", .flag(true)),
        )
        XCTAssertEqual(
            mpvMessage(#"{"event":"property-change","id":4,"name":"time-pos","data":1}"#),
            .property("time-pos", .number(1)),
        )
        XCTAssertEqual(
            mpvMessage(#"{"event":"property-change","id":4,"name":"time-pos"}"#),
            .property("time-pos", .none),
        )
        XCTAssertNil(mpvMessage("not json"))
    }

    /// JSON's true and 1 are both numbers to Foundation: which a property is goes by its name.
    func testAFlagAndANumberAreToldApart() {
        for name in ["pause", "eof-reached", "paused-for-cache"] {
            XCTAssertEqual(
                mpvMessage(#"{"event":"property-change","name":"\#(name)","data":true}"#),
                .property(name, .flag(true)),
            )
            XCTAssertEqual(
                mpvMessage(#"{"event":"property-change","name":"\#(name)","data":false}"#),
                .property(name, .flag(false)),
            )
        }
        for name in ["time-pos", "duration"] {
            XCTAssertEqual(
                mpvMessage(#"{"event":"property-change","name":"\#(name)","data":1}"#),
                .property(name, .number(1)),
            )
            XCTAssertEqual(
                mpvMessage(#"{"event":"property-change","name":"\#(name)","data":0}"#),
                .property(name, .number(0)),
            )
        }
    }

    func testAPlayerThatGoesAwayIsIdle() {
        var playback = MpvPlayback()
        let opened = playback.open(source())
        _ = load(&playback, opened)
        playback.playerGone()
        XCTAssertEqual(playback.status, .idle)
    }
}
