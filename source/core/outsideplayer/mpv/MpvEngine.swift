import CoreHostApi
import CoreOutsidePlayerApi
import FeaturePlayerApi
import Foundation
import SwiftMultiplatformRuntime

/// A video engine that is mpv, in a window of its own or drawing on the terminal, told what to do
/// over its control channel. The thin part: it owns the link and passes commands and lines between
/// it and `MpvPlayback`, which has the rules. Main thread only, as every `VideoEngine`.
public final class MpvEngine: VideoEngine, OutsidePlayer, @unchecked Sendable {
    /// The place is told this often at most: mpv says it with every frame.
    private static let positionStepMs: Int64 = 250

    private var playback = MpvPlayback()
    private let link: MpvLink
    private let onRelease: (Task<Void, Never>) -> Void
    private var released = false
    private let position = mutableStateOf(Int64(0))
    private let duration = mutableStateOf(Int64(0))
    private let shownStatus = mutableStateOf(VideoStatus.idle)
    private let plays = mutableStateOf(true)
    private let shownTracks = mutableStateOf([VideoEngineTrack]())
    private let away = mutableStateOf(false)

    /// Where this mpv shows the video.
    public let picture: PlayerPicture
    /// Let go of: mpv is being taken down, or is gone.
    public var isReleased: Bool { released }

    /// `after`: what must be done before mpv starts. `onRelease`: the work of taking mpv down, for
    /// whoever must wait for it before the command ends.
    public init(
        program: String,
        extraOptions: [String],
        picture: PlayerPicture,
        after: [Task<Void, Never>],
        processes: any PlayerProcesses,
        channels: any PlayerChannels,
        onRelease: @escaping (Task<Void, Never>) -> Void,
    ) {
        link = MpvLink(processes: processes, channels: channels)
        self.picture = picture
        self.onRelease = onRelease
        send(playback.connected())
        link.start(
            program: program,
            extraOptions: extraOptions,
            picture: picture,
            after: after,
            onLine: { [weak self] line in self?.took(line) },
            onEnd: { [weak self] asked, failure in self?.ended(asked: asked, failure: failure) },
        )
    }

    // MARK: State

    public var positionMs: Int64 { position.value }
    public var status: VideoStatus { shownStatus.value }
    public var playWhenReady: Bool { plays.value }
    public var tracks: [VideoEngineTrack] { shownTracks.value }
    /// mpv draws the subtitles in its own window.
    public var subtitleText: String { "" }
    /// As mpv says it, in ms; 0 until it knows. State.
    public var durationMs: Int64 { duration.value }
    /// mpv went away without being asked: the viewer closed its window. State.
    public var wentAway: Bool { away.value }
    /// The started program, for a test.
    public var process: (any PlayerProcess)? { link.started }

    // MARK: Commands

    public func open(_ source: VideoSource) { send(playback.open(source)) }
    public func play() { send(playback.play()) }
    public func pause() { send(playback.pause()) }
    public func seek(toMs: Int64, exact: Bool) { send(playback.seek(toMs: toMs, exact: exact)) }
    public func setSpeed(_ speed: Float) { send(playback.setSpeed(speed)) }
    public func setMuted(_ muted: Bool) { send(playback.setMuted(muted)) }
    /// mpv has no session of the system's to hold back.
    public func setSessionGoesBack(_ on: Bool) {}
    public func selectAudio(_ trackId: String) { send(playback.selectAudio(trackId)) }
    public func selectSubtitle(_ trackId: String?) { send(playback.selectSubtitle(trackId)) }

    public func release() {
        guard !released else { return }
        released = true
        let quit = playback.quit()[0].line
        let link = link
        onRelease(Task { await link.close(quitLine: quit) })
    }

    // MARK: Between the link and the rules

    private func send(_ commands: [MpvCommand]) {
        guard !released else { return }
        for command in commands { link.send(command.line) }
        publish()
    }

    private func took(_ line: String) {
        guard !released, let message = mpvMessage(line) else { return }
        send(playback.take(message))
    }

    private func ended(asked: Bool, failure: String?) {
        guard !released, !asked else { return }
        if let failure { playback.failed(failure) } else { playback.playerGone() }
        publish()
        if failure == nil { away.value = true }
    }

    /// Each state is set only when it differs, so that only what reads it is drawn again.
    private func publish() {
        let now = playback.positionMs
        let status = playback.status
        if abs(now - position.value) >= Self.positionStepMs || status != shownStatus.value {
            position.value = now
        }
        if duration.value != playback.durationMs { duration.value = playback.durationMs }
        if shownStatus.value != status { shownStatus.value = status }
        if plays.value != playback.playWhenReady { plays.value = playback.playWhenReady }
        let tracks = playback.tracks
        if shownTracks.value != tracks { shownTracks.value = tracks }
    }
}
