import FeaturePlayerApi
import SwiftMultiplatformRuntime

// What a player's screen does besides drawing, for a screen that is not the app's own (the
// terminal's). The rules are this module's (`playbackEvents`, `fallBack`, `TrackSelection`); the
// app's screen has the same two effects, private to it.

/// Tells the presenter when the player pauses or plays, reaches the end, and leaves it again, and
/// moves on from a stream that fails or plays with no sound: the next way of playing it.
@Composable
public func TellPlayback(_ nowPlaying: NowPlaying, eventSink: @escaping (PlayerEvent) -> Void) {
    let engine = nowPlaying.player.controller.engine
    let status = remember(ObjectIdentifier(engine)) { derivedStateOf { engine.status } }.value
    let tracks = remember(ObjectIdentifier(engine)) { derivedStateOf { engine.tracks } }.value
    let before = remember(ObjectIdentifier(engine)) { mutableStateOf(VideoStatus.idle) }
    let send = rememberUpdatedState(eventSink)
    let options = rememberUpdatedState(nowPlaying.streamOptions)
    let hasAudio = nowPlaying.settings[.audio] != nil

    LaunchedEffect(status) { _ in
        for event in playbackEvents(from: before.value, to: status) { send.value(event) }
        before.value = status
    }
    let silent = tracks.contains { $0.kind == .video } && !tracks.contains { $0.kind == .audio }
    LaunchedEffect(status, silent) { _ in
        if let event = fallBack(
            status: status,
            tracks: tracks,
            hasAudio: hasAudio,
            options: options.value,
        ) {
            send.value(event)
        }
    }
}

/// A directly played file has every track: play the picked ones (a transcode has only those).
/// Applied when the player knows the tracks, and again whenever the picks change.
@Composable
public func ApplyTrackPicks(_ nowPlaying: NowPlaying) {
    let engine = nowPlaying.player.controller.engine
    let tracks = remember(ObjectIdentifier(engine)) { derivedStateOf { engine.tracks } }.value
    let selection =
        nowPlaying.stream.method != .directPlay
        ? nil
        : TrackSelection.of(
            tracks,
            fileAudio: nowPlaying.fileAudio,
            fileSubtitles: nowPlaying.fileSubtitles,
            audioPosition: nowPlaying.audioPosition,
            subtitlePosition: nowPlaying.subtitlePosition,
            sidecarId: nowPlaying.sidecarSubtitle?.id,
            subtitlesOff: nowPlaying.subtitlesOff,
        )
    LaunchedEffect(selection?.audio, selection.map { String(describing: $0.subtitle) }) { _ in
        guard let selection else { return }
        if let audio = selection.audio { engine.selectAudio(audio) }
        switch selection.subtitle {
            case .unchanged: break
            case .off: engine.selectSubtitle(nil)
            case .track(let id): engine.selectSubtitle(id)
        }
    }
}
