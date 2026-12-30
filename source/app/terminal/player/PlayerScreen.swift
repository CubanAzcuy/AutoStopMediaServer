import CoreOutsidePlayerApi
import CoreNavigation
import CorePresenter
import CoreUILogic
import FeatureMainApi
import FeaturePlayerApi
import FeaturePlayerImpl
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// An arrow that is held sends key after key and no "let go": the skips are over when none has come for this long.
private let skipRestsMillis = 400
private let barCells = 40

/// "1:02:03", or "2:03" under an hour.
func clockText(_ milliseconds: Int64) -> String {
    let seconds = max(milliseconds, 0) / 1000
    let (hours, minutes, rest) = (seconds / 3600, seconds / 60 % 60, seconds % 60)
    let padded = { (number: Int64) in number < 10 ? "0\(number)" : "\(number)" }
    return hours > 0 ? "\(hours):\(padded(minutes)):\(padded(rest))" : "\(minutes):\(padded(rest))"
}

/// The bar of a title `positionMs` into `durationMs`, `cells` wide.
func barText(_ positionMs: Int64, of durationMs: Int64, cells: Int) -> String {
    guard durationMs > 0, cells > 0 else { return String(repeating: "─", count: max(cells, 0)) }
    let done = Int(min(max(Double(positionMs) / Double(durationMs), 0), 1) * Double(cells))
    return String(repeating: "━", count: done) + String(repeating: "─", count: cells - done)
}

/// The player: mpv shows the video in a window of its own, and here are its title, where it is, and the keys; or mpv draws the video
/// on the terminal, and only the keys are here. Every key goes through the
/// presenter, so its rules hold; leaving the screen closes mpv.
@Composable
func PlayerScreen(_ parts: HourGlassParts, key: TitlePlayer, navigator: any Navigator) {
    let screen = rememberPresenter { parts.player(PlayerLaunch(key: key, engines: parts.playing.engines)) }.present(navigator: navigator)
    let state = screen.state
    let send = screen.eventSink
    LaunchedEffect(0) { _ in parts.playing.opened() }

    Column(Modifier.fillMaxSize()) {
        Panel(state.nowPlaying?.title ?? "Playing", modifier: Modifier.weight(1).fillMaxWidth()) {
            Column(Modifier.fillMaxSize().padding(horizontal: 1), spacing: 1) {
                if let nowPlaying = state.nowPlaying {
                    NowPlayingPanel(nowPlaying, playing: parts.playing, send: send, onStop: { navigator.back() })
                } else if let error = state.error {
                    Text("Couldn't play: \(error)", color: .red)
                    if state.canRetry { Shortcut(.character("r"), "retry") { send(.retry) } }
                } else {
                    Row(spacing: 1) {
                        Spinner()
                        Text(state.loadingMessage.map { "Loading \($0.destination)…" } ?? "Loading…")
                    }
                }
            }
        }
        StatusLine(parts.notices, keys: keysOf(state))
    }
    BackHandler { navigator.back() }
    Shortcut(.character("q"), "stop") { navigator.back() }
}

private func keysOf(_ state: PlayerState) -> String {
    guard let nowPlaying = state.nowPlaying else { return state.canRetry ? "r retry · esc back" : "esc back" }
    var keys = ["space pause", "←→ 10 s"]
    if nowPlaying.hasPreviousEpisode || nowPlaying.hasNextEpisode { keys.append("p n episode") }
    if nowPlaying.settings.audio?.changeable == true { keys.append("a audio") }
    if nowPlaying.settings.subtitles?.changeable == true { keys.append("s subtitles") }
    return (keys + ["q stop"]).joined(separator: " · ")
}

/// The option after the picked one, round to the first.
private func nextOption(_ choice: PlaybackChoice) -> PlaybackOption? {
    guard choice.changeable else { return nil }
    let at = choice.options.firstIndex { $0.id == choice.selectedId } ?? -1
    return choice.options[(at + 1) % choice.options.count]
}

@Composable
private func NowPlayingPanel(_ nowPlaying: NowPlaying, playing: TerminalPlaying, send: EventSink<PlayerEvent>, onStop: @escaping () -> Void) {
    let terminal = LocalTerminal.current
    let engine = nowPlaying.player.controller.engine
    let outside = engine as? MpvEngine
    let positionMs = engine.positionMs
    let durationMs = nowPlaying.durationMs ?? outside?.durationMs ?? 0
    // Counted up with every skip; when it rests, the picture goes to the place itself.
    let skips = remember { mutableStateOf(0) }

    TellPlayback(nowPlaying, eventSink: { send($0) })
    ApplyTrackPicks(nowPlaying)
    // The video on the terminal: the screen is mpv's while this is here. Nothing below is seen then, and every key still works.
    if let outside, outside.picture == .thisTerminal {
        DisposableEffect(ObjectIdentifier(outside)) {
            playing.lend(terminal)
            return { playing.giveBack(terminal, from: outside) }
        }
    }
    // The viewer closed mpv's window: that is a stop, and leaving reports it as one.
    let wentAway = outside?.wentAway ?? false
    LaunchedEffect(wentAway) { _ in if wentAway { onStop() } }
    LaunchedEffect(skips.value) { _ in
        guard skips.value > 0 else { return }
        try? await delay(skipRestsMillis)
        if !Task.isCancelled { send(.skipEnded) }
    }

    Text(nowPlaying.picks, style: .dim)
    Text(stateText(engine.status, nowPlaying), style: .bold)
    Row(spacing: 1) {
        Text(clockText(positionMs))
        Text(barText(positionMs, of: durationMs, cells: barCells), color: .cyan)
        Text(durationMs > 0 ? clockText(durationMs) : "--:--")
    }
    if let notice = nowPlaying.notice { Text(notice, color: .yellow) }
    if outside?.picture != .thisTerminal { Text("The video is in mpv's window. Its own keys work there too.", style: .dim) }
    if let audio = nowPlaying.settings.audio?.selected { Text("Audio      \(audio.short)", style: .dim) }
    if let subtitles = nowPlaying.settings.subtitles?.selected { Text("Subtitles  \(subtitles.short)", style: .dim) }

    // One box for the keys, so that they take no lines of their own.
    Box {
        Shortcut(.character(" "), "pause") { send(.playPause) }
        Shortcut(.right, "forward") {
            send(.skip(forward: true))
            skips.value += 1
        }
        Shortcut(.left, "back", enabled: nowPlaying.rewindAllowed) {
            send(.skip(forward: false))
            skips.value += 1
        }
        Shortcut(.character("n"), "next episode", enabled: nowPlaying.hasNextEpisode) { send(.nextEpisode) }
        Shortcut(.character("p"), "previous episode", enabled: nowPlaying.hasPreviousEpisode) { send(.previousEpisode) }
        Shortcut(.character("a"), "audio", enabled: nowPlaying.settings.audio?.changeable == true) {
            if let next = nowPlaying.settings.audio.flatMap(nextOption) { send(.optionPicked(.audio, next.id)) }
        }
        Shortcut(.character("s"), "subtitles", enabled: nowPlaying.settings.subtitles?.changeable == true) {
            if let next = nowPlaying.settings.subtitles.flatMap(nextOption) { send(.optionPicked(.subtitles, next.id)) }
        }
    }
}

private func stateText(_ status: VideoStatus, _ nowPlaying: NowPlaying) -> String {
    if nowPlaying.ended { return "■ Ended" }
    if let scan = nowPlaying.scan { return scan.label }
    switch status {
    case .idle, .buffering: return "… Starting"
    case .playing: return "▶ Playing"
    case .paused: return "⏸ Paused"
    case .ended: return "■ Ended"
    case .failed: return "✕ Stopped"
    }
}
