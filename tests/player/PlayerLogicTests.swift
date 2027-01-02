import CoreUILogic
import DataLibraryApi
import FeatureShellFakes
import Foundation
import SdkApi
import XCTest

@testable import FeaturePlayerApi
@testable import FeaturePlayerImpl

@MainActor
final class PlayerLogicTests: XCTestCase {
    private final class FakeTape: Tape {
        var positionMs: Int64
        var speed: Float = 1
        var paused = false
        init(_ positionMs: Int64) { self.positionMs = positionMs }
        func fastForward(speed: Float) { self.speed = speed }
        func startRewind() { paused = true }
        func rewind(toMs: Int64) { positionMs = max(toMs, 0) }
        func playNormally(paused: Bool) {
            speed = 1
            self.paused = paused
        }
    }

    func testEachPressStepsUpThenBackToPlaying() {
        let first = TapeScan.after(nil, .fastForward)
        let second = TapeScan.after(first, .fastForward)
        let third = TapeScan.after(second, .fastForward)
        XCTAssertEqual([first, second, third].compactMap { $0?.speed }, [1.5, 3, 6])
        XCTAssertNil(TapeScan.after(third, .fastForward))
        XCTAssertEqual(
            TapeScan.after(TapeScan(.fastForward, 6), .rewind),
            TapeScan(.rewind, 1.5),
        )
        XCTAssertEqual(TapeScan(.rewind, 1.5).label, "◀◀ 1.5×")
        XCTAssertEqual(TapeScan(.fastForward, 3).label, "▶▶ 3×")
    }

    func testRewindStepsBackAndStopsPausedAtTheStart() async throws {
        let tape = FakeTape(1_000)
        let deck = TapeDeck(
            tape: tape,
            wait: { _ in try await Task.sleep(for: .milliseconds(20)) },
        )
        deck.press(.rewind)
        XCTAssertEqual(deck.scan.value, TapeScan(.rewind, 1.5))
        try await waitUntil { deck.scan.value == nil }
        XCTAssertEqual(tape.positionMs, 0)
        XCTAssertNil(deck.scan.value)
        XCTAssertTrue(tape.paused)
    }

    func testPlayStopsTheTapeWhereItIs() async throws {
        let tape = FakeTape(60_000)
        let deck = TapeDeck(
            tape: tape,
            wait: { _ in try await Task.sleep(for: .milliseconds(20)) },
        )
        deck.press(.rewind)
        try await waitUntil { tape.positionMs < 60_000 }
        deck.playNormally()
        let stopped = tape.positionMs
        XCTAssertTrue(stopped < 60_000)
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(tape.positionMs, stopped)
        XCTAssertFalse(tape.paused)
        deck.press(.fastForward)
        deck.press(.fastForward)
        XCTAssertEqual(tape.speed, 3)
    }

    func testTheSpeedsThatAreSilent() {
        let engine = FakeEngine()
        let video = VideoPlayer(engine: engine)
        video.fastForward(speed: 1.5)
        XCTAssertFalse(engine.muted)
        video.fastForward(speed: 3)
        XCTAssertTrue(engine.muted)
        video.playNormally(paused: false)
        XCTAssertFalse(engine.muted)
    }

    func testStoppingTheTapeAtTheEndDoesNotStartItOver() {
        let engine = FakeEngine()
        let video = VideoPlayer(engine: engine)
        engine.pause()
        engine.status = .ended
        video.playNormally(paused: false)
        XCTAssertEqual(engine.status, .ended)
    }

    func testChaptersSkipLikeACdPlayer() {
        let engine = FakeEngine()
        let controller = PlaybackController(engine: engine)
        let chapters: [Int64] = [0, 60_000, 120_000]
        engine.positionMs = 59_500
        controller.seekToNextChapter(chapters)
        XCTAssertEqual(engine.positionMs, 120_000)
        engine.positionMs = 70_000
        controller.seekToPreviousChapter(chapters)
        XCTAssertEqual(engine.positionMs, 60_000)
        engine.positionMs = 61_000
        controller.seekToPreviousChapter(chapters)
        XCTAssertEqual(engine.positionMs, 0)
    }

    private func options(playing: Int) -> [StreamOption] {
        (0..<2).map { StreamOption(label: "Stream \($0)", detail: "", selected: $0 == playing) }
    }

    func testAFailedStreamTriesTheNextAndTheLastOneIsTold() {
        XCTAssertEqual(
            fallBack(
                status: .failed("ERROR_CODE_DECODER_INIT_FAILED"),
                tracks: [],
                hasAudio: true,
                options: options(playing: 0),
            ),
            .streamSelected(1),
        )
        XCTAssertEqual(
            fallBack(
                status: .failed("ERROR_CODE_DECODER_INIT_FAILED"),
                tracks: [],
                hasAudio: true,
                options: options(playing: 1),
            ),
            .playbackFailed("ERROR_CODE_DECODER_INIT_FAILED"),
        )
    }

    private let all: Set<Rung> = [.original, .p1080, .p720, .p480]

    func testAutoTakesTheServersOrder() {
        XCTAssertNil(chooseQuality(Situation(offered: all, filmBitrate: 80_000_000)))
        XCTAssertNil(chooseQuality(Situation(offered: [.p1080, .p720], filmBitrate: nil)))
    }

    func testAutoGoesDownForTheNetworkToLessThanTheFilm() {
        func next(_ playing: Rung, _ trouble: StreamTrouble?, film: Int? = 30_000_000) -> Rung? {
            chooseQuality(
                Situation(playing: playing, offered: all, filmBitrate: film, trouble: trouble)
            )
        }
        XCTAssertNil(next(.original, nil))
        XCTAssertNil(next(.original, .server))
        XCTAssertNil(next(.original, .frames))
        XCTAssertEqual(next(.original, .network), .p1080)
        XCTAssertEqual(next(.p1080, .network), .p720)
        XCTAssertNil(next(.p480, .network))
        // Only to less than the film itself.
        XCTAssertEqual(next(.original, .network, film: 3_000_000), .p480)
        XCTAssertNil(next(.original, .network, film: 1_500_000))
        XCTAssertEqual(next(.original, .network, film: nil), .p1080)
    }

    func testAutoGoesDownForASlowServerOnlyWhereItConverts() {
        func next(_ playing: Rung, fullSize: Bool = false) -> Rung? {
            chooseQuality(
                Situation(
                    playing: playing,
                    offered: all,
                    filmBitrate: 80_000_000,
                    trouble: .server,
                    fullSizeConversion: fullSize,
                )
            )
        }
        // The film's own picture: a smaller one would be more work, not less.
        XCTAssertNil(next(.original))
        // Converted at the film's own size: 1080p first.
        XCTAssertEqual(next(.p1080, fullSize: true), .p1080)
        XCTAssertEqual(next(.p1080), .p720)
        XCTAssertNil(next(.p480))
        // Once only: a smaller picture hardly speeds up a server that is slow at reading the film.
        XCTAssertNil(
            chooseQuality(
                Situation(
                    playing: .p1080,
                    offered: all,
                    filmBitrate: 80_000_000,
                    trouble: .server,
                    steppedForServer: true,
                )
            )
        )
    }

    func testAutoGoesBackUpAfterTheNetworkOnlyWithRoomAndNoHigherThanItWas() {
        func next(
            _ playing: Rung,
            ceiling: Rung? = .original,
            room: Int?,
            offered: Set<Rung>? = nil,
            film: Int? = 30_000_000,
        ) -> Rung? {
            chooseQuality(
                Situation(
                    playing: playing,
                    offered: offered ?? all,
                    filmBitrate: film,
                    networkCeiling: ceiling,
                    roomBps: room,
                )
            )
        }
        // One rung at a time, with half as much again as the rung above needs.
        XCTAssertEqual(next(.p480, room: 6_000_000), .p720)
        XCTAssertNil(next(.p480, room: 5_999_999))
        XCTAssertEqual(next(.p720, room: 12_000_000), .p1080)
        XCTAssertEqual(next(.p1080, room: 45_000_000), .original)
        XCTAssertNil(next(.p1080, room: 44_999_999))
        // The film's own picture needs its own bitrate; not known, it isn't gone back to.
        XCTAssertNil(next(.p1080, room: 900_000_000, film: nil))
        // Never above where it stepped down from, and not at all without a step down for the
        // network.
        XCTAssertNil(next(.p720, ceiling: .p720, room: 900_000_000))
        XCTAssertEqual(next(.p480, ceiling: .p720, room: 900_000_000), .p720)
        XCTAssertNil(next(.p720, ceiling: nil, room: 900_000_000))
        XCTAssertNil(next(.p720, room: nil))
        // A rung the server doesn't offer is passed over.
        XCTAssertEqual(
            next(.p480, room: 12_000_000, offered: [.original, .p1080, .p480]),
            .p1080,
        )
        // Trouble comes first: no going up then.
        XCTAssertNil(
            chooseQuality(
                Situation(
                    playing: .p720,
                    offered: all,
                    filmBitrate: 30_000_000,
                    trouble: .frames,
                    networkCeiling: .original,
                    roomBps: 900_000_000,
                )
            )
        )
        // The viewer's own pick is never changed.
        XCTAssertEqual(
            chooseQuality(
                Situation(
                    wish: .p720,
                    playing: .p720,
                    offered: all,
                    filmBitrate: 30_000_000,
                    networkCeiling: .original,
                    roomBps: 900_000_000,
                )
            ),
            nil,
        )
    }

    func testAllTheServersReasonsAreNamedEachMatchedWhole() {
        var stream = PlaybackStream(
            method: .transcode,
            format: .hls,
            url: "https://media.example/m.m3u8?TranscodeReasons=VideoCodecTagNotSupported",
        )
        stream.converted = true
        XCTAssertEqual(how(stream), "Converted (video codec tag)")
        stream.url =
            "https://media.example/m.m3u8?TranscodeReasons=VideoRangeTypeNotSupported%2CAudioCodecNotSupported%2CVideoLevelNotSupported"
        XCTAssertEqual(how(stream), "Converted (HDR kind, video level)")
        stream.url = "https://media.example/m.m3u8?TranscodeReasons=SomethingNew"
        XCTAssertEqual(how(stream), "Converted (somethingnew)")
    }

    func testAQualityPickedByHandStays() {
        func pick(_ wish: QualityWish, playing: Rung?, offered: Set<Rung>? = nil) -> Rung? {
            chooseQuality(
                Situation(
                    wish: wish,
                    playing: playing,
                    offered: offered ?? all,
                    filmBitrate: 80_000_000,
                    trouble: .network,
                )
            )
        }
        XCTAssertEqual(pick(.original, playing: nil), .original)
        XCTAssertEqual(pick(.p1080, playing: .original), .p1080)
        XCTAssertEqual(pick(.p480, playing: .p1080), .p480)
        XCTAssertNil(pick(.p720, playing: .p720))
        XCTAssertEqual(pick(.original, playing: nil, offered: [.p1080, .p720]), .p1080)
    }

    func testWhereAStreamStandsAndTheLineAboutIt() {
        var stream = PlaybackStream(
            method: .directStream,
            format: .hls,
            url: "https://media.example/m.m3u8?TranscodeReasons=ContainerNotSupported",
        )
        XCTAssertEqual(rung(of: stream), .original)
        XCTAssertEqual(how(stream), "Repackaged for the container")
        XCTAssertEqual(
            how(stream, format: "mkv, h264, aac"),
            "Repackaged for the container (mkv, h264, aac)",
        )
        stream.url = "https://media.example/m.m3u8?TranscodeReasons=VideoCodecNotSupported"
        XCTAssertEqual(rung(of: stream), .p1080)
        XCTAssertEqual(how(stream), "Converted (video codec)")
        stream.url = "https://media.example/m.m3u8?TranscodeReasons=ContainerBitrateExceedsLimit"
        XCTAssertEqual(how(stream), "Converted (network too slow for it)")
        stream.url = "https://media.example/m.m3u8?a=1&AllowVideoStreamCopy=false"
        XCTAssertEqual(rung(of: stream), .p1080)
        XCTAssertEqual(how(stream), "Converted (after an error)")
        stream.height = 480
        XCTAssertEqual(rung(of: stream), .p480)
        XCTAssertEqual(index(of: .p480, in: [stream]), 0)
        XCTAssertNil(index(of: .original, in: [stream]))
        let file = PlaybackStream(method: .directPlay, format: .file, url: "")
        XCTAssertEqual(rung(of: file), .original)
        XCTAssertEqual(how(file), "Direct")
        XCTAssertEqual(how(file, format: "mp4, hevc, eac3"), "Direct (mp4, hevc, eac3)")
        XCTAssertEqual(index(of: .original, in: [file, stream]), 0)
        XCTAssertNil(
            index(of: .original, in: [stream, file]),
            "the file only where the server puts it first",
        )
        let stats = StreamStats(
            width: 1280,
            height: 720,
            bitrate: 4_100_000,
            speed: 1.44,
            frames: 1200,
            droppedFrames: 3,
            loadedSeconds: 32.6,
        )
        XCTAssertEqual(
            statusLine(how: "Repackaged", stats: stats),
            """
            Repackaged · 1280x720 · 4.1 Mbps · server 1.4x · 3 of 1200 frames dropped · 32 s \
            loaded
            """,
        )
        XCTAssertEqual(statusLine(how: "Direct", stats: nil), "Direct")
    }

    func testAPictureWithoutSoundTriesTheNext() {
        let picture = VideoEngineTrack(id: "0:0", kind: .video, label: "1080p", isSelected: true)
        XCTAssertEqual(
            fallBack(
                status: .playing,
                tracks: [picture],
                hasAudio: true,
                options: options(playing: 0),
            ),
            .streamSelected(1),
        )
        XCTAssertNil(
            fallBack(
                status: .playing,
                tracks: [picture],
                hasAudio: false,
                options: options(playing: 0),
            )
        )
        XCTAssertNil(
            fallBack(status: .playing, tracks: [], hasAudio: true, options: options(playing: 0))
        )
        XCTAssertNil(
            fallBack(
                status: .playing,
                tracks: [picture],
                hasAudio: true,
                options: options(playing: 1),
            )
        )
    }

    func testWhatThePresenterIsTold() {
        XCTAssertEqual(
            playbackEvents(from: .buffering, to: .playing),
            [.replaying, .pausedChanged(false)],
        )
        XCTAssertEqual(
            playbackEvents(from: .playing, to: .paused),
            [.replaying, .pausedChanged(true)],
        )
        XCTAssertEqual(playbackEvents(from: .playing, to: .ended), [.ended])
        XCTAssertEqual(playbackEvents(from: .playing, to: .playing), [])
    }

    private func track(
        _ id: String,
        _ kind: VideoEngineTrack.Kind,
        selected: Bool = false,
        label: String = "",
        language: String = "",
        codec: String = "",
        channels: Int = 0,
        fileID: String = "",
        isExternal: Bool = false,
        isForced: Bool = false,
    ) -> VideoEngineTrack {
        VideoEngineTrack(
            id: id,
            kind: kind,
            label: label,
            isSelected: selected,
            language: language,
            codec: codec,
            channels: channels,
            isForced: isForced,
            fileID: fileID,
            isExternal: isExternal,
        )
    }

    func testAnUnsupportedTrackMissingFromTheMiddleIsToldByCodecAndChannels() {
        let file = [
            FileTrack(language: "eng", codec: "eac3", channels: 6),
            FileTrack(language: "eng", codec: "truehd", channels: 8),
            FileTrack(language: "eng", codec: "aac", channels: 2),
        ]
        let tracks = [
            track("1", .audio, language: "en", codec: "eac3", channels: 6),
            track("3", .audio, language: "en", codec: "aac", channels: 2),
        ]
        XCTAssertEqual(matchTracks(file, tracks).mapValues(\.id), [0: "1", 2: "3"])
    }

    func testTwoEnglishTracksAreToldByCodecOrChannelsAlone() {
        let codecs = [
            FileTrack(language: "eng", codec: "dca", channels: 6),
            FileTrack(language: "eng", codec: "ac3", channels: 6),
        ]
        // Listed the other way round.
        let byCodec = [
            track("2", .audio, language: "en", codec: "ac3", channels: 6),
            track("1", .audio, language: "en", codec: "dts", channels: 6),
        ]
        XCTAssertEqual(matchTracks(codecs, byCodec).mapValues(\.id), [0: "1", 1: "2"])
        let channels = [
            FileTrack(language: "eng", codec: "aac", channels: 2),
            FileTrack(language: "eng", codec: "aac", channels: 6),
        ]
        let onlySurround = [track("2", .audio, language: "en", codec: "aac", channels: 6)]
        XCTAssertEqual(matchTracks(channels, onlySurround).mapValues(\.id), [1: "2"])
    }

    func testAPictureSubtitleNamedAsThePlayerNamesItIsMatched() {
        let file = [
            FileTrack(language: "eng", isPicture: true, codec: "PGSSUB"),
            FileTrack(language: "eng", codec: "srt"),
        ]
        let tracks = [
            track("1", .subtitle, language: "en", codec: "subrip"),
            track("2", .subtitle, language: "en", codec: "hdmv_pgs_subtitle"),
        ]
        XCTAssertEqual(matchTracks(file, tracks).mapValues(\.id), [0: "2", 1: "1"])
    }

    func testTheNumberInTheFileTellsAlikeTracksApart() {
        let file = [
            FileTrack(language: "eng", codec: "ac3", index: 1),
            FileTrack(language: "eng", codec: "ac3", index: 2),
        ]
        // Only the second is listed.
        let apple = [track("a", .audio, language: "en", codec: "ac3", fileID: "2")]
        XCTAssertEqual(matchTracks(file, apple, fileIdOffset: 0).mapValues(\.id), [1: "a"])
        let android = [track("b", .audio, language: "en", codec: "ac3", fileID: "3")]
        XCTAssertEqual(matchTracks(file, android, fileIdOffset: 1).mapValues(\.id), [1: "b"])
        // With every track listed, Android goes by order, whatever the file numbers them.
        let both = [
            track("c", .audio, language: "en", codec: "ac3", fileID: "1"),
            track("d", .audio, language: "en", codec: "ac3", fileID: "2"),
        ]
        XCTAssertEqual(
            matchTracks(file, both, fileIdOffset: 1).mapValues(\.id),
            [0: "c", 1: "d"],
        )
    }

    func testAnExternalSubtitleFileNeverAnswersForOneInTheFile() {
        let file = [FileTrack(language: "eng", codec: "subrip")]
        let tracks = [
            track(
                "1:0",
                .subtitle,
                label: "sidecar-7",
                language: "en",
                codec: "subrip",
                isExternal: true,
            ),
            track("0:3", .subtitle, language: "en", codec: "subrip"),
        ]
        XCTAssertEqual(
            selection(tracks, subtitles: file, subtitlePosition: 0)?.subtitle,
            .track("0:3"),
        )
        XCTAssertEqual(selection(tracks, sidecarId: "sidecar-7")?.subtitle, .track("1:0"))
        XCTAssertEqual(
            matchTracks([FileTrack(language: "eng", isExternal: true)], tracks).mapValues(\.id),
            [0: "1:0"],
        )
    }

    func testTheFilesForcedMarkIsGoneByOnlyWhereItIsRead() {
        let file = [FileTrack(language: "eng", isForced: true), FileTrack(language: "eng")]
        let tracks = [
            track("3", .subtitle, language: "en"),
            track("4", .subtitle, language: "en", isForced: true),
        ]
        XCTAssertEqual(
            matchTracks(file, tracks, trustsFlags: true).mapValues(\.id),
            [0: "4", 1: "3"],
        )
        XCTAssertEqual(
            matchTracks(file, tracks, trustsFlags: false).mapValues(\.id),
            [0: "3", 1: "4"],
        )
    }

    func testTheBufferIsItsPartOfTheAppsMemory() {
        XCTAssertEqual(videoBufferBytes(appMemoryMB: 192), 76 * 1024 * 1024)
        XCTAssertNil(videoBufferBytes(appMemoryMB: 0))
    }

    private func selection(
        _ tracks: [VideoEngineTrack],
        audio: [FileTrack] = [],
        subtitles: [FileTrack] = [],
        audioPosition: Int? = nil,
        subtitlePosition: Int? = nil,
        sidecarId: String? = nil,
        subtitlesOff: Bool = false,
    ) -> TrackSelection? {
        TrackSelection.of(
            tracks,
            file: FileSelection(
                audio: audio,
                subtitles: subtitles,
                audioPosition: audioPosition,
                subtitlePosition: subtitlePosition,
                sidecarId: sidecarId,
                subtitlesOff: subtitlesOff,
            ),
        )
    }

    func testTracksWithNothingToTellThemByAreSelectedByTheirPlace() {
        let tracks = [
            track("0:0", .video, selected: true), track("1:0", .audio, selected: true),
            track("2:0", .audio),
            track("3:0", .subtitle), track("4:0", .subtitle, label: "sidecar-7"),
        ]
        let two = [FileTrack(), FileTrack()]
        XCTAssertEqual(
            selection(
                tracks,
                audio: two,
                subtitles: [FileTrack()],
                audioPosition: 1,
                subtitlePosition: 0,
            ),
            TrackSelection(audio: "2:0", subtitle: .track("3:0")),
        )
        XCTAssertEqual(
            selection(tracks, audio: two, audioPosition: 0, sidecarId: "sidecar-7"),
            TrackSelection(audio: nil, subtitle: .track("4:0")),
        )
        XCTAssertEqual(
            selection(tracks, subtitles: [FileTrack()], subtitlePosition: 0, subtitlesOff: true),
            TrackSelection(audio: nil, subtitle: .unchanged),
        )
        XCTAssertNil(selection([], audio: two, audioPosition: 0, subtitlePosition: 0))
    }

    func testAnAudioTrackMissingFromTheMiddleDoesNotShiftTheRest() {
        let file = [
            FileTrack(language: "eng", title: "English - AC3 5.1"),
            FileTrack(language: "fre", title: "French - TrueHD 7.1"),
            FileTrack(language: "ger", title: "German - AAC stereo"), FileTrack(language: "jpn"),
        ]
        // The French one can't be played here, so the player doesn't list it.
        let tracks = [
            track("1:0", .audio, selected: true, label: "English", language: "en"),
            track("3:0", .audio, label: "German", language: "de"),
            track("4:0", .audio, label: "Japanese", language: "ja"),
        ]
        XCTAssertEqual(selection(tracks, audio: file, audioPosition: 2)?.audio, "3:0")
        XCTAssertEqual(selection(tracks, audio: file, audioPosition: 3)?.audio, "4:0")
        XCTAssertNil(selection(tracks, audio: file, audioPosition: 1)?.audio)
    }

    func testTwoTracksOfOneLanguageGoByNameThenOrder() {
        let file = [
            FileTrack(language: "eng", title: "English - Stereo"), FileTrack(language: "fre"),
            FileTrack(language: "eng", title: "Commentary"),
        ]
        let tracks = [
            track("1:0", .audio, selected: true, label: "English", language: "en"),
            track("3:0", .audio, label: "Commentary", language: "en"),
        ]
        XCTAssertEqual(selection(tracks, audio: file, audioPosition: 2)?.audio, "3:0")
        XCTAssertNil(selection(tracks, audio: file, audioPosition: 0)?.audio)
    }

    func testAPictureSubtitleThePlayerLeavesOutDoesNotShiftTheRest() {
        let file = [
            FileTrack(language: "eng"), FileTrack(language: "eng", isPicture: true),
            FileTrack(language: "eng"),
            FileTrack(language: "spa", isPicture: true), FileTrack(language: "dut"),
        ]
        let tracks = [
            track("2:0", .subtitle, label: "English", language: "en"),
            track("4:0", .subtitle, label: "English", language: "en"),
            track("6:0", .subtitle, label: "Dutch", language: "nl"),
        ]
        XCTAssertEqual(
            selection(tracks, subtitles: file, subtitlePosition: 2)?.subtitle,
            .track("4:0"),
        )
        XCTAssertEqual(
            selection(tracks, subtitles: file, subtitlePosition: 4)?.subtitle,
            .track("6:0"),
        )
        // The picked one isn't there to be shown: nothing else is shown in its stead.
        XCTAssertEqual(
            selection(tracks, subtitles: file, subtitlePosition: 3)?.subtitle,
            .unchanged,
        )
        XCTAssertEqual(
            selection(tracks, subtitles: file, subtitlePosition: 1)?.subtitle,
            .unchanged,
        )
    }

    func testAPlayerThatListsPictureSubtitlesKeepsThemInOrder() {
        let file = [FileTrack(language: "eng", isPicture: true), FileTrack(language: "eng")]
        let tracks = [
            track("2", .subtitle, language: "eng"), track("3", .subtitle, language: "eng"),
        ]
        XCTAssertEqual(
            selection(tracks, subtitles: file, subtitlePosition: 0)?.subtitle,
            .track("2"),
        )
        XCTAssertEqual(
            selection(tracks, subtitles: file, subtitlePosition: 1)?.subtitle,
            .track("3"),
        )
    }

    func testForcedSubtitlesAreToldFromFullOnesWhereThePlayerSaysSo() {
        let file = [FileTrack(language: "eng", isForced: true), FileTrack(language: "eng")]
        let tracks = [
            track("3:0", .subtitle, label: "English", language: "en"),
            track("4:0", .subtitle, label: "English (forced)", language: "en"),
        ]
        XCTAssertEqual(
            selection(tracks, subtitles: file, subtitlePosition: 0)?.subtitle,
            .track("4:0"),
        )
        XCTAssertEqual(
            selection(tracks, subtitles: file, subtitlePosition: 1)?.subtitle,
            .track("3:0"),
        )
    }

    func testAKnownLanguageIsNeverAnsweredWithAnother() {
        let tracks = [
            track("1:0", .audio, selected: true, language: "en"),
            track("2:0", .audio, language: "de"),
        ]
        XCTAssertNil(
            selection(tracks, audio: [FileTrack(language: "fra")], audioPosition: 0)?.audio
        )
        XCTAssertEqual(languageKey("en-US"), "en")
        XCTAssertNil(languageKey("und"))
    }

    func testOnlyTextFilesAreLoadedAsSubtitles() {
        let text = SubtitleTrack(
            id: "3",
            codec: "ass",
            isExternal: true,
            url: "http://den.media.example/file?x=1",
        )
        XCTAssertEqual(text.toSidecar()?.mimeType, "text/x-ssa")
        XCTAssertNil(
            SubtitleTrack(
                id: "4",
                codec: "pgssub",
                isExternal: true,
                url: "http://den.media.example/file.sup",
            )
            .toSidecar()
        )
        XCTAssertNil(SubtitleTrack(id: "5", codec: "srt").toSidecar())
    }

    func testAnotherVersionGoesBackToItsDefaultTracks() {
        let other = MediaVersion(
            id: "w",
            name: "4K",
            audio: [AudioTrack(id: "9", isDefault: true)],
        )
        let picks = Picks(versionId: "v", audioId: "1", subtitleId: "2")
            .with(.version, "w", [other])
        XCTAssertEqual(picks, Picks(versionId: "w", audioId: "9", subtitleId: nil))
    }
}
