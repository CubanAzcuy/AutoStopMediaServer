import CoreUILogic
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

    private func track(_ id: String, _ kind: VideoEngineTrack.Kind, selected: Bool = false, label: String = "",
                       language: String = "") -> VideoEngineTrack {
        VideoEngineTrack(id: id, kind: kind, label: label, isSelected: selected, language: language)
    }

    private func selection(_ tracks: [VideoEngineTrack], audio: [FileTrack] = [], subtitles: [FileTrack] = [], audioPosition: Int? = nil,
                           subtitlePosition: Int? = nil, sidecarId: String? = nil, subtitlesOff: Bool = false) -> TrackSelection? {
        TrackSelection.of(tracks, fileAudio: audio, fileSubtitles: subtitles, audioPosition: audioPosition, subtitlePosition: subtitlePosition,
                          sidecarId: sidecarId, subtitlesOff: subtitlesOff)
    }

    func testTracksWithNothingToTellThemByAreSelectedByTheirPlace() {
        let tracks = [track("0:0", .video, selected: true), track("1:0", .audio, selected: true), track("2:0", .audio),
                      track("3:0", .subtitle), track("4:0", .subtitle, label: "sidecar-7")]
        let two = [FileTrack(), FileTrack()]
        XCTAssertEqual(selection(tracks, audio: two, subtitles: [FileTrack()], audioPosition: 1, subtitlePosition: 0),
                       TrackSelection(audio: "2:0", subtitle: .track("3:0")))
        XCTAssertEqual(selection(tracks, audio: two, audioPosition: 0, sidecarId: "sidecar-7"),
                       TrackSelection(audio: nil, subtitle: .track("4:0")))
        XCTAssertEqual(selection(tracks, subtitles: [FileTrack()], subtitlePosition: 0, subtitlesOff: true),
                       TrackSelection(audio: nil, subtitle: .unchanged))
        XCTAssertNil(selection([], audio: two, audioPosition: 0, subtitlePosition: 0))
    }

    func testAnAudioTrackMissingFromTheMiddleDoesNotShiftTheRest() {
        let file = [FileTrack(language: "eng", title: "English - AC3 5.1"), FileTrack(language: "fre", title: "French - TrueHD 7.1"),
                    FileTrack(language: "ger", title: "German - AAC stereo"), FileTrack(language: "jpn")]
        // The French one can't be played here, so the player doesn't list it.
        let tracks = [track("1:0", .audio, selected: true, label: "English", language: "en"), track("3:0", .audio, label: "German", language: "de"),
                      track("4:0", .audio, label: "Japanese", language: "ja")]
        XCTAssertEqual(selection(tracks, audio: file, audioPosition: 2)?.audio, "3:0")
        XCTAssertEqual(selection(tracks, audio: file, audioPosition: 3)?.audio, "4:0")
        XCTAssertNil(selection(tracks, audio: file, audioPosition: 1)?.audio)
    }

    func testTwoTracksOfOneLanguageGoByNameThenOrder() {
        let file = [FileTrack(language: "eng", title: "English - Stereo"), FileTrack(language: "fre"),
                    FileTrack(language: "eng", title: "Commentary")]
        let tracks = [track("1:0", .audio, selected: true, label: "English", language: "en"),
                      track("3:0", .audio, label: "Commentary", language: "en")]
        XCTAssertEqual(selection(tracks, audio: file, audioPosition: 2)?.audio, "3:0")
        XCTAssertNil(selection(tracks, audio: file, audioPosition: 0)?.audio)
    }

    func testAPictureSubtitleThePlayerLeavesOutDoesNotShiftTheRest() {
        let file = [FileTrack(language: "eng"), FileTrack(language: "eng", isPicture: true), FileTrack(language: "eng"),
                    FileTrack(language: "spa", isPicture: true), FileTrack(language: "dut")]
        let tracks = [track("2:0", .subtitle, label: "English", language: "en"), track("4:0", .subtitle, label: "English", language: "en"),
                      track("6:0", .subtitle, label: "Dutch", language: "nl")]
        XCTAssertEqual(selection(tracks, subtitles: file, subtitlePosition: 2)?.subtitle, .track("4:0"))
        XCTAssertEqual(selection(tracks, subtitles: file, subtitlePosition: 4)?.subtitle, .track("6:0"))
        // The picked one isn't there to be shown: nothing else is shown in its stead.
        XCTAssertEqual(selection(tracks, subtitles: file, subtitlePosition: 3)?.subtitle, .unchanged)
        XCTAssertEqual(selection(tracks, subtitles: file, subtitlePosition: 1)?.subtitle, .unchanged)
    }

    func testAPlayerThatListsPictureSubtitlesKeepsThemInOrder() {
        let file = [FileTrack(language: "eng", isPicture: true), FileTrack(language: "eng")]
        let tracks = [track("2", .subtitle, language: "eng"), track("3", .subtitle, language: "eng")]
        XCTAssertEqual(selection(tracks, subtitles: file, subtitlePosition: 0)?.subtitle, .track("2"))
        XCTAssertEqual(selection(tracks, subtitles: file, subtitlePosition: 1)?.subtitle, .track("3"))
    }

    func testForcedSubtitlesAreToldFromFullOnesWhereThePlayerSaysSo() {
        let file = [FileTrack(language: "eng", isForced: true), FileTrack(language: "eng")]
        let tracks = [track("3:0", .subtitle, label: "English", language: "en"),
                      track("4:0", .subtitle, label: "English (forced)", language: "en")]
        XCTAssertEqual(selection(tracks, subtitles: file, subtitlePosition: 0)?.subtitle, .track("4:0"))
        XCTAssertEqual(selection(tracks, subtitles: file, subtitlePosition: 1)?.subtitle, .track("3:0"))
    }

    func testAKnownLanguageIsNeverAnsweredWithAnother() {
        let tracks = [track("1:0", .audio, selected: true, language: "en"), track("2:0", .audio, language: "de")]
        XCTAssertNil(selection(tracks, audio: [FileTrack(language: "fra")], audioPosition: 0)?.audio)
        XCTAssertEqual(languageKey("en-US"), "en")
        XCTAssertNil(languageKey("und"))
    }

    func testOnlyTextFilesAreLoadedAsSubtitles() {
        let text = SubtitleTrack(id: "3", codec: "ass", isExternal: true, url: "http://den.media.example/file?x=1")
        XCTAssertEqual(text.toSidecar()?.mimeType, "text/x-ssa")
        XCTAssertNil(SubtitleTrack(id: "4", codec: "pgssub", isExternal: true, url: "http://den.media.example/file.sup").toSidecar())
        XCTAssertNil(SubtitleTrack(id: "5", codec: "srt").toSidecar())
    }

    func testAnotherVersionGoesBackToItsDefaultTracks() {
        let other = MediaVersion(id: "w", name: "4K", audio: [AudioTrack(id: "9", isDefault: true)])
        let picks = Picks(versionId: "v", audioId: "1", subtitleId: "2").with(.version, "w", [other])
        XCTAssertEqual(picks, Picks(versionId: "w", audioId: "9", subtitleId: nil))
    }
}
