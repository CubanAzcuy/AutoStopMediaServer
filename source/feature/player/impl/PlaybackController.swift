import FeaturePlayerApi
import SdkApi
import SwiftMultiplatformRuntime

/// Playback itself, for `PlayerPresenter` and the screen: the video player and the tape (rewind, fast forward). The presenter says what to
/// play; this does it. Main thread only.
public final class PlaybackController: @unchecked Sendable {
    /// What the bar's back / forward buttons and the arrow keys move by.
    static let skipMs: Int64 = 10_000
    /// Next chapter skips one starting within this of now (it's the one just jumped to).
    private static let chapterGraceMs: Int64 = 1_000
    /// Previous chapter restarts this one if more than this into it.
    private static let restartChapterMs: Int64 = 3_000

    private let video: VideoPlayer
    private let deck: TapeDeck

    public init(engine: any VideoEngine) {
        video = VideoPlayer(engine: engine)
        deck = TapeDeck(tape: video)
    }

    /// What the screen draws.
    public var engine: any VideoEngine { video.engine }

    public var positionMs: Int64 { video.engine.positionMs }

    /// Rewinding or fast forwarding; nil when playing normally. State.
    public var scan: TapeScan? { deck.scan.value }

    public func play(_ stream: PlaybackStream, startMs: Int64, title: String, startPaused: Bool, subtitle: SidecarSubtitle?) {
        video.play(stream, startMs: startMs, title: title, startPaused: startPaused, subtitle: subtitle)
    }

    public func retry() { video.retry() }

    public func tapePressed(_ direction: TapeDirection) { deck.press(direction) }

    public func playNormally() { deck.playNormally() }

    public func togglePlayPause() {
        if engine.playWhenReady && engine.status != .ended { engine.pause() } else { engine.play() }
    }

    public func skip(forward: Bool) {
        engine.seek(toMs: max(positionMs + (forward ? Self.skipMs : -Self.skipMs), 0))
    }

    public func seek(toMs: Int64) { engine.seek(toMs: max(toMs, 0)) }

    /// From the start again, after the end.
    public func playAgain() {
        engine.seek(toMs: 0)
        engine.play()
    }

    /// To the next chapter's start, if there's one after where it's playing.
    public func seekToNextChapter(_ chapterStartsMs: [Int64]) {
        let now = positionMs
        if let next = chapterStartsMs.first(where: { $0 > now + Self.chapterGraceMs }) { engine.seek(toMs: next) }
    }

    /// To this chapter's start; or, if it's only just started (under 3 s in), to the one before, like a CD player's back button.
    public func seekToPreviousChapter(_ chapterStartsMs: [Int64]) {
        let now = positionMs
        let current = chapterStartsMs.last { $0 <= now } ?? 0
        let target = now - current > Self.restartChapterMs ? current : chapterStartsMs.last { $0 < current } ?? 0
        engine.seek(toMs: target)
    }

    public func close() {
        deck.stop()
        engine.release()
    }
}
