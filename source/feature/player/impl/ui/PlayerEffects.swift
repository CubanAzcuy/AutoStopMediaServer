import CorePresenter
import CoreUI
import CoreUILogic
import FeaturePlayerApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime
import SwiftMultiplatformVideo

/// Tells the presenter when the player pauses or plays, reaches the end, and leaves it again, and
/// moves on from a stream that fails or plays with no sound (audio this box can't decode or pass
/// on, e.g. DTS to Bluetooth headphones): the next way of playing it.
@Composable
func TellPlayback(_ nowPlaying: NowPlaying, eventSink: @escaping (PlayerEvent) -> Void) {
    let engine = nowPlaying.player.controller.engine
    let status = remember(ObjectIdentifier(engine)) { derivedStateOf { engine.status } }.value
    let tracks = remember(ObjectIdentifier(engine)) { derivedStateOf { engine.tracks } }.value
    let before = remember(ObjectIdentifier(engine)) { mutableStateOf(VideoStatus.idle) }
    let send = rememberUpdatedState(eventSink)
    let options = rememberUpdatedState(nowPlaying.streamOptions)
    let hasAudio = nowPlaying.settings[.audio] != nil
    let trouble = remember(ObjectIdentifier(engine)) { derivedStateOf { engine.trouble } }.value

    let room = remember(ObjectIdentifier(engine)) { derivedStateOf { engine.roomBps } }.value
    LaunchedEffect(trouble) { _ in
        if let trouble { send.value(.streamTrouble(trouble)) }
    }
    LaunchedEffect(room) { _ in
        if let room { send.value(.streamRoom(room)) }
    }
    LaunchedEffect(status) { _ in
        for event in playbackEvents(from: before.value, to: status) { send.value(event) }
        before.value = status
    }
    let silent = tracks.contains { $0.kind == .video } && !tracks.contains { $0.kind == .audio }
    let opened = nowPlaying.player.controller.opened
    LaunchedEffect(status, silent, opened) { _ in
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
func ApplyTrackPicks(_ nowPlaying: NowPlaying) {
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

/// A phone's player fills the screen: no system bars, and the phone turned to the video's way up
/// once its size is known.
@Composable
func FullScreenWhileShown(_ engine: any VideoEngine) {
    let library = engine as? LibraryVideoEngine
    let sized = remember(ObjectIdentifier(engine)) {
        derivedStateOf { (library?.player.snapshot.value.videoWidth ?? 0) > 0 }
    }
    .value
    LaunchedEffect(ObjectIdentifier(engine), sized) { _ in
        if sized { library?.player.setFullScreen(true) }
    }
}
