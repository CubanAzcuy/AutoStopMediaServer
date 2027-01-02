import FeaturePlayerApi
import SdkApi
import SwiftMultiplatformRuntime

/// One showing's video player: what is opened on the engine, and the tape's moves on it. Made and
/// released by the `PlaybackController`.
final class VideoPlayer: Tape {
    /// Fast forward this fast or faster plays no sound (like a tape).
    private static let silentFromSpeed: Float = 3

    let engine: any VideoEngine
    /// The stream playing now (switching to another keeps the place).
    private var playing: String?
    /// The subtitle file loaded with it, by `SidecarSubtitle.id`; nil: none.
    private var loadedSubtitle: String?
    /// The source last opened, to open again after an error.
    private var source: VideoSource?
    /// How many sources have been opened. State: a failure of one is not the failure of the one
    /// before, even when the two read the same and nothing was seen in between.
    let opened = mutableStateOf(0)
    private var count = 0

    init(engine: any VideoEngine) { self.engine = engine }

    /// Plays `stream`: from `startMs` the first time (the resume point, a chapter), from where it
    /// was when switching streams (e.g. falling back to the server's transcode). `startPaused` only
    /// counts the first time. `subtitle` is a subtitle file to load with it: one not loaded yet
    /// reloads the same stream where it is, playing or paused as it was. Without one, what's loaded
    /// stays (it's just not selected). `smoothly`: a switch goes over without a pause where the
    /// engine can, the stream playing going on until the new one is ready.
    func play(
        _ stream: PlaybackStream,
        startMs: Int64,
        title: String,
        startPaused: Bool,
        subtitle: SidecarSubtitle?,
        smoothly: Bool = false,
    ) {
        let sameStream = stream.url == playing
        if sameStream && (subtitle == nil || subtitle?.id == loadedSubtitle) { return }
        let first = playing == nil
        let paused = sameStream ? !engine.playWhenReady : first && startPaused
        let next = VideoSource(
            url: stream.url,
            headers: stream.headers,
            startPositionMs: first ? startMs : engine.positionMs,
            title: title,
            isHls: stream.format == .hls,
            subtitle: subtitle,
        )
        let smooth = smoothly && !first && !sameStream && subtitle?.id == loadedSubtitle
        playing = stream.url
        loadedSubtitle = subtitle?.id
        source = next
        if smooth { engine.switchTo(next) } else { engine.open(next) }
        countOpened()
        if paused { engine.pause() }
    }

    /// After an error: the same stream again, from where it stopped.
    func retry() {
        guard var again = source else { return }
        again.startPositionMs = engine.positionMs
        engine.open(again)
        countOpened()
    }

    /// The count is kept apart, so that whoever opens isn't composed again by having read it.
    private func countOpened() {
        count += 1
        opened.value = count
    }

    var positionMs: Int64 { engine.positionMs }

    /// Fast forward: plays at `speed` times normal, silent from `silentFromSpeed`.
    func fastForward(speed: Float) {
        engine.setSpeed(speed)
        engine.setMuted(speed >= Self.silentFromSpeed)
        playUnlessEnded()
    }

    /// Ready to rewind: paused and silent.
    func startRewind() {
        engine.setSpeed(1)
        engine.setMuted(true)
        engine.pause()
    }

    /// Shows `toMs` while rewinding.
    func rewind(toMs: Int64) { engine.seek(toMs: max(toMs, 0), exact: false) }

    /// Back to normal: 1×, sound on; playing unless `paused`.
    func playNormally(paused: Bool) {
        engine.setSpeed(1)
        engine.setMuted(false)
        if paused { engine.pause() } else { playUnlessEnded() }
    }

    /// `play` on an ended video starts it over, which stopping the tape must not (Media3's
    /// `playWhenReady` doesn't).
    private func playUnlessEnded() {
        if engine.status != .ended { engine.play() }
    }
}
