import DataLibraryApi
import FeaturePlayerApi
@testable import FeaturePlayerImpl
import Foundation
import SdkApi
import XCTest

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
        XCTAssertEqual(TapeScan.after(TapeScan(.fastForward, 6), .rewind), TapeScan(.rewind, 1.5))
        XCTAssertEqual(TapeScan(.rewind, 1.5).label, "◀◀ 1.5×")
        XCTAssertEqual(TapeScan(.fastForward, 3).label, "▶▶ 3×")
    }

    func testRewindStepsBackAndStopsPausedAtTheStart() async throws {
        let tape = FakeTape(1_000)
        let deck = TapeDeck(tape: tape, wait: { _ in try await Task.sleep(for: .milliseconds(20)) })
        deck.press(.rewind)
        XCTAssertEqual(deck.scan.value, TapeScan(.rewind, 1.5))
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(tape.positionMs, 0)
        XCTAssertNil(deck.scan.value)
        XCTAssertTrue(tape.paused)
    }

    func testPlayStopsTheTapeWhereItIs() async throws {
        let tape = FakeTape(60_000)
        let deck = TapeDeck(tape: tape, wait: { _ in try await Task.sleep(for: .milliseconds(20)) })
        deck.press(.rewind)
        try await Task.sleep(for: .milliseconds(100))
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
        (0 ..< 2).map { StreamOption(label: "Stream \($0)", detail: "", selected: $0 == playing) }
    }

    func testAFailedStreamTriesTheNextAndTheLastOneIsTold() {
        XCTAssertEqual(fallBack(status: .failed("ERROR_CODE_DECODER_INIT_FAILED"), tracks: [], hasAudio: true, options: options(playing: 0)),
                       .streamSelected(1))
        XCTAssertEqual(fallBack(status: .failed("ERROR_CODE_DECODER_INIT_FAILED"), tracks: [], hasAudio: true, options: options(playing: 1)),
                       .playbackFailed("ERROR_CODE_DECODER_INIT_FAILED"))
    }

    func testAPictureWithoutSoundTriesTheNext() {
        let picture = VideoEngineTrack(id: "0:0", kind: .video, label: "1080p", isSelected: true)
        XCTAssertEqual(fallBack(status: .playing, tracks: [picture], hasAudio: true, options: options(playing: 0)), .streamSelected(1))
        XCTAssertNil(fallBack(status: .playing, tracks: [picture], hasAudio: false, options: options(playing: 0)))
        XCTAssertNil(fallBack(status: .playing, tracks: [], hasAudio: true, options: options(playing: 0)))
        XCTAssertNil(fallBack(status: .playing, tracks: [picture], hasAudio: true, options: options(playing: 1)))
    }

    func testWhatThePresenterIsTold() {
        XCTAssertEqual(playbackEvents(from: .buffering, to: .playing), [.replaying, .pausedChanged(false)])
        XCTAssertEqual(playbackEvents(from: .playing, to: .paused), [.replaying, .pausedChanged(true)])
        XCTAssertEqual(playbackEvents(from: .playing, to: .ended), [.ended])
        XCTAssertEqual(playbackEvents(from: .playing, to: .playing), [])
    }

    private func track(_ id: String, _ kind: VideoEngineTrack.Kind, selected: Bool = false, label: String = "") -> VideoEngineTrack {
        VideoEngineTrack(id: id, kind: kind, label: label, isSelected: selected)
    }

    func testThePickedTracksAreSelectedByTheirPlace() {
        let tracks = [track("0:0", .video, selected: true), track("1:0", .audio, selected: true), track("2:0", .audio),
                      track("3:0", .subtitle), track("4:0", .subtitle, label: "sidecar-7")]
        XCTAssertEqual(TrackSelection.of(tracks, audioPosition: 1, subtitlePosition: 0, sidecarId: nil, subtitlesOff: false),
                       TrackSelection(audio: "2:0", subtitle: .track("3:0")))
        XCTAssertEqual(TrackSelection.of(tracks, audioPosition: 0, subtitlePosition: nil, sidecarId: "sidecar-7", subtitlesOff: false),
                       TrackSelection(audio: nil, subtitle: .track("4:0")))
        XCTAssertEqual(TrackSelection.of(tracks, audioPosition: nil, subtitlePosition: 0, sidecarId: nil, subtitlesOff: true),
                       TrackSelection(audio: nil, subtitle: .unchanged))
        XCTAssertNil(TrackSelection.of([], audioPosition: 0, subtitlePosition: 0, sidecarId: nil, subtitlesOff: false))
    }

    func testOnlyTextFilesAreLoadedAsSubtitles() {
        let text = SubtitleTrack(id: "3", codec: "ass", isExternal: true, url: "http://den.media.example/file?x=1")
        XCTAssertEqual(text.toSidecar()?.mimeType, "text/x-ssa")
        XCTAssertNil(SubtitleTrack(id: "4", codec: "pgssub", isExternal: true, url: "http://den.media.example/file.sup").toSidecar())
        XCTAssertNil(SubtitleTrack(id: "5", codec: "srt").toSidecar())
    }

    func testTheChoicesWording() {
        let version = MediaVersion(id: "v", name: "1080p", container: "mkv", bitrateBps: 18_400_000,
                                   video: VideoTrack(id: "0", codec: "hevc", width: 1920, height: 1080),
                                   audio: [AudioTrack(id: "1", title: "Commentary", codec: "eac3", channels: 6)],
                                   subtitles: [SubtitleTrack(id: "2", codec: "subrip", isForced: true)])
        let choices = playbackChoicesOf([version], versionId: "v", audioId: "1", subtitleId: nil)
        XCTAssertEqual(choices[.version]?.selected?.short, "1080p (HEVC)")
        XCTAssertEqual(choices[.version]?.selected?.detail, "MKV · 18 Mbps")
        XCTAssertEqual(choices[.audio]?.selected?.short, "Commentary (DD+ 5.1)")
        XCTAssertEqual(choices[.subtitles]?.options.map(\.short), ["Off", "Subtitles 1 Forced (SRT)"])
        XCTAssertEqual(languageName("ger", locale: Locale(identifier: "en_US")), "German")
        XCTAssertNil(languageName("und"))
    }

    func testAnotherVersionGoesBackToItsDefaultTracks() {
        let other = MediaVersion(id: "w", name: "4K", audio: [AudioTrack(id: "9", isDefault: true)])
        let picks = Picks(versionId: "v", audioId: "1", subtitleId: "2").with(.version, "w", [other])
        XCTAssertEqual(picks, Picks(versionId: "w", audioId: "9", subtitleId: nil))
    }
}
