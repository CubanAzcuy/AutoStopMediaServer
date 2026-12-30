import CoreHostApi
import CoreOutsidePlayerApi
import FeaturePlayerApi
import Foundation
import SwiftMultiplatformRuntime

/// A video engine that is mpv, in a window of its own or drawing on the terminal, told what to do over its control channel. The thin part: it owns the link and
/// passes commands and lines between it and `MpvPlayback`, which has the rules. Main thread only, as every `VideoEngine`.
final class MpvEngine: VideoEngine, @unchecked Sendable {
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
    let picture: PlayerPicture
    /// Let go of: mpv is being taken down, or is gone.
    var isReleased: Bool { released }

    /// `after`: what must be done before mpv starts. `onRelease`: the work of taking mpv down, for whoever must wait for it before the
    /// command ends.
    init(program: String, extraOptions: [String], picture: PlayerPicture, after: [Task<Void, Never>], processes: any PlayerProcesses,
         channels: any PlayerChannels, onRelease: @escaping (Task<Void, Never>) -> Void) {
        link = MpvLink(processes: processes, channels: channels)
        self.picture = picture
        self.onRelease = onRelease
        send(playback.connected())
        link.start(program: program, extraOptions: extraOptions, picture: picture, after: after,
                   onLine: { [weak self] line in self?.took(line) },
                   onEnd: { [weak self] asked, failure in self?.ended(asked: asked, failure: failure) })
    }

    // MARK: State

    var positionMs: Int64 { position.value }
    var status: VideoStatus { shownStatus.value }
    var playWhenReady: Bool { plays.value }
    var tracks: [VideoEngineTrack] { shownTracks.value }
    /// mpv draws the subtitles in its own window.
    var subtitleText: String { "" }
    /// As mpv says it, in ms; 0 until it knows. State.
    var durationMs: Int64 { duration.value }
    /// mpv went away without being asked: the viewer closed its window. State.
    var wentAway: Bool { away.value }
    /// The started program, for a test.
    var process: (any PlayerProcess)? { link.started }

    // MARK: Commands

    func open(_ source: VideoSource) { send(playback.open(source)) }
    func play() { send(playback.play()) }
    func pause() { send(playback.pause()) }
    func seek(toMs: Int64, exact: Bool) { send(playback.seek(toMs: toMs, exact: exact)) }
    func setSpeed(_ speed: Float) { send(playback.setSpeed(speed)) }
    func setMuted(_ muted: Bool) { send(playback.setMuted(muted)) }
    /// mpv has no session of the system's to hold back.
    func setSessionGoesBack(_ on: Bool) {}
    func selectAudio(_ trackId: String) { send(playback.selectAudio(trackId)) }
    func selectSubtitle(_ trackId: String?) { send(playback.selectSubtitle(trackId)) }

    func release() {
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
        if abs(now - position.value) >= Self.positionStepMs || status != shownStatus.value { position.value = now }
        if duration.value != playback.durationMs { duration.value = playback.durationMs }
        if shownStatus.value != status { shownStatus.value = status }
        if plays.value != playback.playWhenReady { plays.value = playback.playWhenReady }
        let tracks = playback.tracks
        if shownTracks.value != tracks { shownTracks.value = tracks }
    }
}

/// Makes the terminal's video engines: mpv, found by name on this computer.
final class MpvEngines: VideoEngineFactory, @unchecked Sendable {
    static let program = "mpv"

    private let programs: any ProgramFinder
    private let processes: any PlayerProcesses
    private let channels: any PlayerChannels
    private let hints: any InstallHints
    private let extraOptions: [String]
    private let lock = NSLock()
    private var closing: [Task<Void, Never>] = []
    private var made: [MpvEngine] = []
    private var wanted = PlayerPicture.ownWindow

    /// Where the next engine shows its video.
    var picture: PlayerPicture {
        get { lock.withLock { wanted } }
        set { lock.withLock { wanted = newValue } }
    }

    /// `extraOptions`: more words for mpv, for a test that wants no window or sound.
    init(programs: any ProgramFinder, processes: any PlayerProcesses, channels: any PlayerChannels, hints: any InstallHints,
         extraOptions: [String] = []) {
        self.programs = programs
        self.processes = processes
        self.channels = channels
        self.hints = hints
        self.extraOptions = extraOptions
    }

    /// Why nothing can be played here, with what to do about it; nil when mpv is there.
    var missing: String? {
        programs.path(of: Self.program) == nil ? "mpv is not installed, and it plays the video. \(hints.hint(for: Self.program))" : nil
    }

    /// mpv draws picture subtitles itself.
    var drawsPictureSubtitles: Bool { true }

    func makeEngine(options: VideoEngineOptions) -> any VideoEngine {
        // Without mpv the engine says it failed; Play is refused before it comes to that.
        // On the terminal only one mpv at a time: the one before must have left the screen before the next draws on it.
        let (picture, before) = lock.withLock { (wanted, wanted == .thisTerminal ? closing : []) }
        let engine = MpvEngine(program: programs.path(of: Self.program) ?? Self.program, extraOptions: extraOptions, picture: picture,
                               after: before, processes: processes, channels: channels,
                               onRelease: { [weak self] task in self?.lock.withLock { self?.closing.append(task) } })
        lock.withLock { made.append(engine) }
        return engine
    }

    /// Every engine made so far, oldest first.
    var engines: [MpvEngine] { lock.withLock { made } }

    /// Waits until every mpv that was let go of is gone.
    func allClosed() async {
        let tasks = lock.withLock { closing }
        for task in tasks { await task.value }
    }
}
