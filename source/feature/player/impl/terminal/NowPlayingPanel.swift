import CoreOutsidePlayerApi
import CorePresenter
import CoreUILogic
import FeaturePlayerApi
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// An arrow that is held sends key after key and no "let go": the skips are over when none has come
/// for this long.
private let skipRestsMillis = 400
private let barCells = 40

/// What is playing: its picks, state, place and length, and the keys. With the video drawn on the
/// terminal the screen is the player's while this is here: nothing of it is seen then, and every
/// key still works.
@Composable
func NowPlayingPanel(
    _ nowPlaying: NowPlaying,
    playing: TerminalPlaying,
    send: EventSink<PlayerEvent>,
    modifier: Modifier = .empty,
    onStop: @escaping () -> Void,
) {
    let terminal = LocalTerminal.current
    let engine = nowPlaying.player.controller.engine
    let outside = engine as? any OutsidePlayer
    let positionMs = engine.positionMs
    let durationMs = nowPlaying.durationMs ?? outside?.durationMs ?? 0
    // Counted up with every skip; when it rests, the picture goes to the place itself.
    let skips = remember { mutableStateOf(0) }

    TellPlayback(nowPlaying, eventSink: { send($0) })
    ApplyTrackPicks(nowPlaying)
    if let outside, outside.picture == .thisTerminal {
        DisposableEffect(ObjectIdentifier(outside)) {
            playing.lend(terminal)
            return { playing.giveBack(terminal, from: outside) }
        }
    }
    // The viewer closed the player's window: that is a stop, and leaving reports it as one.
    let wentAway = outside?.wentAway ?? false
    LaunchedEffect(wentAway) { _ in if wentAway { onStop() } }
    LaunchedEffect(skips.value) { _ in
        guard skips.value > 0 else { return }
        try? await delay(skipRestsMillis)
        if !Task.isCancelled { send(.skipEnded) }
    }

    Column(modifier, spacing: 1) {
        Text(nowPlaying.picks, style: .dim)
        Text(stateText(engine.status, nowPlaying), style: .bold)
        Row(spacing: 1) {
            Text(clock(.milliseconds(positionMs)))
            Text(barText(positionMs, of: durationMs, cells: barCells), color: .cyan)
            Text(durationMs > 0 ? clock(.milliseconds(durationMs)) : "--:--")
        }
        if let notice = nowPlaying.notice { Text(notice, color: .yellow) }
        if outside?.picture != .thisTerminal {
            Text("The video is in mpv's window. Its own keys work there too.", style: .dim)
        }
        PickedTracks(nowPlaying)
        PlayingKeys(nowPlaying, send: send, onSkip: { skips.value += 1 })
    }
}

/// The sound and the subtitles picked, a line each.
@Composable
private func PickedTracks(_ nowPlaying: NowPlaying) {
    if let audio = nowPlaying.settings.audio?.selected {
        Text("Audio      \(audio.short)", style: .dim)
    }
    if let subtitles = nowPlaying.settings.subtitles?.selected {
        Text("Subtitles  \(subtitles.short)", style: .dim)
    }
}
