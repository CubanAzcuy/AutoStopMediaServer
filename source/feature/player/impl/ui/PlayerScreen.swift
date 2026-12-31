import CorePresenter
import CoreUI
import CoreUILogic
import FeaturePlayerApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime
import SwiftMultiplatformVideo

private let tvEdge: CGFloat = 48

/// Presentational only: the player. The video, and over it what's playing (top left), the clock and the controls (bottom).
///
/// The video is below the app's drawing and shows through it (see `VideoSurface`), so the screen is only black while there's no video
/// (loading, error).
@Composable
public func PlayerScreen(screen: Screen<PlayerState, PlayerEvent>, onBack: @escaping () -> Void, modifier: Modifier = .empty) {
    let state = screen.state
    // The glass's blur source while there's no video (the board while loading). The video itself can't be blurred.
    let hazeState = remember { HazeState() }
    Box(modifier.fillMaxSize()) {
        if state.nowPlaying == nil {
            Box(Modifier.empty.fillMaxSize().background(Color(0xFF000000)).hazeSource(hazeState)) {}
        }
        if let nowPlaying = state.nowPlaying {
            PlayerContent(nowPlaying, eventSink: { screen.eventSink($0) }, hazeState: hazeState, onBack: onBack)
        } else if let error = state.error, state.canRetry {
            PlaybackStopped("Couldn't play: \(error)", hazeState: hazeState, onRetry: { screen.eventSink(.retry) })
        } else if let error = state.error {
            ScreenError("Couldn't play: \(error)")
        } else if let loading = state.loadingMessage {
            PlaybackStarting(loading, hazeState: hazeState)
        }
        // With a picture, Back is one of the controls.
        if state.nowPlaying == nil {
            CornerBackButton(hazeState: hazeState, onClick: onBack)
        }
    }
}

/// Playback failed part way: why, and OK to try the same stream again.
@Composable
private func PlaybackStopped(_ message: String, hazeState: HazeState, onRetry: @escaping () -> Void) {
    let retry = remember { FocusRequester() }
    Box(Modifier.empty.fillMaxSize()) {
        ScreenError(message)
        HourGlassButton("Retry", hazeState: hazeState, onClick: onRetry,
                        modifier: Modifier.empty.align(.bottomCenter).padding(bottom: tvEdge * 3).focusRequester(retry))
    }
    LaunchedEffect(true) { _ in _ = await retry.requestWhenReady() }
}

/// The video, and over it the title and picks at the top, the timeline and controls below.
@Composable
private func PlayerContent(_ nowPlaying: NowPlaying, eventSink: @escaping (PlayerEvent) -> Void, hazeState: HazeState,
                           onBack: @escaping () -> Void) {
    let engine = nowPlaying.player.controller.engine
    let controls = nowPlaying.controls
    let send = rememberUpdatedState(eventSink)
    // The open playback panel (settings, a setting's options, the stream picker), if any.
    let sheet = remember { mutableStateOf(PlayerSheet?.none) }
    // How much of the bottom the controls take, for the subtitles to stay above them.
    let controlsHeight = remember { mutableStateOf(CGFloat(0)) }
    // How much of the top the title takes, for the stats to stay below it.
    let titleHeight = remember { mutableStateOf(CGFloat(0)) }

    TellPlayback(nowPlaying, eventSink: eventSink)
    ApplyTrackPicks(nowPlaying)
    FullScreenWhileShown(engine)
    WatchStats(engine, nowPlaying.stats != nil || sheet.value != nil)
    // Leaving after the end waits while the playback panel is open.
    LaunchedEffect(sheet.value != nil) { _ in send.value(.optionsShown(sheet.value != nil)) }
    // BACK hides the controls first; with none up (or at the end) it leaves.
    BackHandler(enabled: controls != .hidden && !nowPlaying.ended) { send.value(.hideControls) }
    let scanning = nowPlaying.scan != nil

    let keys = playbackKeys(controls, actions: PlayerKeyActions(
        show: { send.value(.showControls($0)) },
        hide: { send.value(.hideControls) },
        seek: { send.value(.skip(forward: $0)) },
        seekEnded: { send.value(.skipEnded) },
        playPause: { send.value(.playPause) },
        // While the tape runs, either stops it.
        play: { if scanning || !engine.playWhenReady { send.value(.playPause) } },
        pause: { if scanning || engine.playWhenReady { send.value(.playPause) } }))

    // Black round the picture: the surface only clears where the video is.
    Box(Modifier.empty.fillMaxSize().background(Color(0xFF000000)).then(keys)) {
        if let library = engine as? LibraryVideoEngine {
            VideoSurface(engine: library.player, modifier: Modifier.empty.fillMaxSize())
        }
        // Ended: black over the last frame, under the controls.
        if nowPlaying.ended { Box(Modifier.empty.fillMaxSize().background(Color(0xFF000000))) {} }
        TapToShowControls(shown: controls != .hidden, onTap: { send.value($0 ? .hideControls : .showControls(.all)) })
        if let facts = nowPlaying.stats {
            // Under the buttons of a Mac's window too, which stay when the controls go.
            StatsPanel(facts, engine: engine, top: max(controls != .hidden ? titleHeight.value + 8 : 16, windowButtonsInset().top),
                       onClose: { send.value(.statsShown(false)) })
        }
        // Under the controls and over the stats, always shown (the video's surface draws no subtitles itself).
        PlayerSubtitles(engine: engine, controlsShown: controls != .hidden, controlsHeight: controlsHeight, modifier: Modifier.empty.fillMaxSize())
        BufferingSign(nowPlaying, hazeState: hazeState)
        // The tape running fast: "▶▶ 3×" in the corner, controls up or not (like a VCR's screen).
        if let scan = nowPlaying.scan { TapeScanLabel(scan.label, modifier: Modifier.empty.align(.topEnd).safeDrawingPadding().padding(screenSidePadding())) }
        // Only a fade: the controls are a layer over the whole picture, so growing in from a corner reads as a slide.
        AnimatedVisibility(controls != .hidden, modifier: Modifier.empty.fillMaxSize(), enter: fadeIn(), exit: fadeOut()) { _ in
            ControlsOverVideo(nowPlaying, eventSink: eventSink, hazeState: hazeState,
                              onSettings: { sheet.value = .settings }, onControlsHeight: { controlsHeight.value = $0 },
                              onTitleHeight: { titleHeight.value = $0 }, onBack: onBack)
        }
        // Over the controls: it must not be missed.
        WantsAClick(engine, hazeState: hazeState)
    }

    PlayerSheets(sheet.value, nowPlaying: nowPlaying, eventSink: eventSink, onShow: { sheet.value = $0 },
                 position: { nowPlaying.player.controller.positionMs })
}

/// Before the sign shows, so a short wait doesn't flash it; then how long before it says more. A spinner shows by itself (see
/// `playbackSpinner`), and only the words come from here.
private let signAfterMs: UInt64 = 300
private let longWaitMs: UInt64 = playbackSpinner ? 4700 : 6000

/// While the video is waited for (before the first picture, after a seek, when it runs dry): the board that stands for
/// loading, in the middle, and after a while what is taking long.
@Composable
private func BufferingSign(_ nowPlaying: NowPlaying, hazeState: HazeState) {
    let engine = nowPlaying.player.controller.engine
    // Read through these: the position changes several times a second, and only these two facts matter here.
    let waiting = remember(ObjectIdentifier(engine)) {
        derivedStateOf { (engine.status == .buffering || engine.status == .idle) && !engine.needsTap }
    }.value
    let shown = remember { mutableStateOf(false) }
    let long = remember { mutableStateOf(false) }
    LaunchedEffect(waiting) { _ in
        shown.value = false
        long.value = false
        guard waiting else { return }
        do {
            try await Task.sleep(nanoseconds: signAfterMs * 1_000_000)
            shown.value = true
            try await Task.sleep(nanoseconds: longWaitMs * 1_000_000)
            long.value = true
        } catch {}
    }
    if waiting && shown.value, let message = nowPlaying.waitMessage {
        Column(Modifier.empty.fillMaxSize(), verticalArrangement: .center, horizontalAlignment: .center) {
            if !playbackSpinner {
                LoadingBoard(destination: message.destination, phrases: message.phrases, accent: message.accent.color, size: .small,
                             frame: .glass, hazeState: hazeState)
            }
            if long.value {
                BasicText(nowPlaying.stream.method == .transcode ? "The server is converting this video. It can take a while."
                            : "Still loading from the server.",
                          modifier: Modifier.empty.padding(top: playbackSpinner ? 120 : 16).background(Color(0, 0, 0, 0.6), shape: .rounded(10))
                            .padding(horizontal: 16, vertical: 8),
                          style: LocalAppTypography.current.labelLarge.copy(color: Color(0xFFFFFFFF)))
            }
        }
    }
}

/// A browser that wants a click: a button to play, or, playing without sound, one to turn the sound on.
@Composable
private func WantsAClick(_ engine: any VideoEngine, hazeState: HazeState) {
    let needs = remember(ObjectIdentifier(engine)) { derivedStateOf { engine.needsTap } }.value
    let paused = remember(ObjectIdentifier(engine)) { derivedStateOf { engine.status == .paused } }.value
    if needs {
        Box(Modifier.empty.fillMaxSize(), contentAlignment: paused ? .center : .topCenter) {
            HourGlassButton(paused ? "Play" : "Sound off, press to turn on", hazeState: hazeState,
                            onClick: {
                                engine.setMuted(false)
                                engine.play()
                            },
                            // Glass alone can't be read over a bright picture.
                            modifier: Modifier.empty.padding(tvEdge).background(Color(0, 0, 0, 0.7), shape: .rounded(14)))
        }
    }
}

/// A tap (or a click) on the picture shows the controls, and another hides them.
@Composable
private func TapToShowControls(shown: Bool, onTap: @escaping (_ wasShown: Bool) -> Void) {
    let wasShown = rememberUpdatedState(shown)
    let tap = rememberUpdatedState(onTap)
    Box(Modifier.empty.fillMaxSize().pointerInput(true) { scope in
        try await scope.detectTapGestures(onTap: { _ in tap.value(wasShown.value) })
    }) {}
}

/// What's over the video, in the colours of the title last shown behind the app: the video can't be blurred, so the glass buttons get a
/// shade of those colours to blur, rising from the bottom and falling from the top.
@Composable
private func ControlsOverVideo(_ nowPlaying: NowPlaying, eventSink: @escaping (PlayerEvent) -> Void, hazeState: HazeState,
                               onSettings: @escaping () -> Void,
                               onControlsHeight: @escaping (CGFloat) -> Void, onTitleHeight: @escaping (CGFloat) -> Void,
                               onBack: @escaping () -> Void) {
    // Read only while there are controls to draw it: nothing wakes for it while they are hidden.
    let position = rememberPlayerPosition(nowPlaying.player.controller.engine)
    let average = (LocalBackdrop.current?.shown?.glassColors ?? LocalGlassColors.current).average
    let colors = GlassColors(isDark: true, average: average)
    CompositionLocalProvider(LocalGlassColors.provides(colors)) {
        Box(Modifier.empty.fillMaxSize().hazeSource(hazeState).background(controlsShade(colors))) {}
        ControlsLaidOut(nowPlaying, eventSink: eventSink, hazeState: hazeState, position: position, onSettings: onSettings,
                        onControlsHeight: onControlsHeight, onTitleHeight: onTitleHeight, onBack: onBack)
    }
}

/// Strong at the bottom, where the buttons are; lighter at the top, under the title; none over the middle of the picture.
private func controlsShade(_ colors: GlassColors) -> Brush {
    let clear = colors.shade(0)
    return Brush.verticalGradient([colors.shade(0.6), clear, clear, clear, colors.shade(0.9)])
}

/// The title and picks at the top, the time, the bar and the buttons below.
@Composable
private func ControlsLaidOut(_ nowPlaying: NowPlaying, eventSink: @escaping (PlayerEvent) -> Void, hazeState: HazeState,
                               position: MutableState<Int64>, onSettings: @escaping () -> Void,
                               onControlsHeight: @escaping (CGFloat) -> Void, onTitleHeight: @escaping (CGFloat) -> Void,
                               onBack: @escaping () -> Void) {
    let phone = LocalLayoutStyle.current == .phone
    let remote = LocalInputStyle.current == .remote
    let edge = screenSidePadding()
    // The buttons, or only the title and time; kept as it was while the controls fade out.
    let withButtons = remember { mutableStateOf(false) }
    let controls = nowPlaying.controls
    SideEffect { if controls != .hidden { withButtons.value = controls == .all } }
    let notes = [nowPlaying.picks, nowPlaying.notice].compactMap { $0 }.joined(separator: "\n")

    Box(Modifier.empty.fillMaxSize().safeDrawingPadding()) {
        Column(Modifier.empty.align(.topStart).onSizeChanged { onTitleHeight($0.height) }
                   .padding(start: edge, top: windowButtonsLine() == nil ? max(edge, windowButtonsInset().top) : 0, end: phone ? edge + 56 : edge), spacing: 12) {
            HeaderBackSlot(columnStart: edge) { GlassBackButton(hazeState: hazeState, onClick: onBack) }
            TitleBlock(nowPlaying.title, notes, modifier: .empty)
        }
        // A phone's bar is full: the settings go to the top corner.
        if phone && withButtons.value {
            PlaybackSettingsButton(hazeState: hazeState, onClick: onSettings, modifier: Modifier.empty.align(.topEnd).padding(edge))
        }
        Column(Modifier.empty.align(.bottomCenter).fillMaxWidth().onSizeChanged { onControlsHeight($0.height) }
                .padding(start: edge, end: edge, bottom: edge),
               verticalArrangement: .spacedBy(phone ? 12 : 16), horizontalAlignment: .center) {
            // The time so far and the length: one view (see `PlaybackTime`).
            PlaybackTime(position: position, durationMs: nowPlaying.durationMs)
            let loaded = rememberLoaded(nowPlaying.player.controller.engine)
            if !remote, let durationMs = nowPlaying.durationMs {
                PlaybackTimeline(position: position, loaded: loaded, durationMs: durationMs, onTouch: { eventSink(.showControls(controls)) },
                                 onSeek: {
                                     position.value = nowPlaying.rewindAllowed ? $0 : max($0, position.value)
                                     eventSink(.seekTo($0))
                                     eventSink(.showControls(controls))
                                 })
            }
            if withButtons.value {
                ControlButtons(nowPlaying, eventSink: eventSink, hazeState: hazeState, withSettings: !phone, onSettings: onSettings)
            }
        }
    }
}

/// The row of buttons, with the settings at its far end; play / pause takes the focus as it appears.
@Composable
private func ControlButtons(_ nowPlaying: NowPlaying, eventSink: @escaping (PlayerEvent) -> Void, hazeState: HazeState,
                            withSettings: Bool, onSettings: @escaping () -> Void) {
    let focusMap = remember { FocusMap() }
    let engine = nowPlaying.player.controller.engine
    let playing = remember(ObjectIdentifier(engine)) { derivedStateOf { engine.status == .playing || engine.status == .buffering } }.value
    let chapters = nowPlaying.chapterStartsMs
    // Like a tape: each press 1.5×, 3×, 6×, then playing again; play stops it.
    let rewind: (() -> Void)? = nowPlaying.rewindAllowed ? { eventSink(.tapePressed(.rewind)) } : nil
    // An episode: previous goes to the episode before; a movie: its previous chapter.
    let previousChapter: (() -> Void)? = nowPlaying.hasPreviousEpisode ? { eventSink(.previousEpisode) }
        : !chapters.isEmpty && nowPlaying.rewindAllowed ? { eventSink(.previousChapter) } : nil
    // An episode: next goes to the next episode; a movie: its next chapter.
    let nextChapter: (() -> Void)? = nowPlaying.hasNextEpisode ? { eventSink(.nextEpisode) }
        : !chapters.isEmpty ? { eventSink(.nextChapter) } : nil

    Box(Modifier.empty.fillMaxWidth()) {
        PlaybackBar(hazeState: hazeState, onPrevious: rewind, onPlayPause: { eventSink(.playPause) },
                    onNext: { eventSink(.tapePressed(.fastForward)) }, modifier: Modifier.empty.align(.center),
                    isPlaying: nowPlaying.scan == nil && playing && !nowPlaying.ended, onPreviousChapter: previousChapter,
                    onNextChapter: nextChapter, playPauseRequester: focusMap.requester(.playPause))
        // Volume and full screen at the near end, where the platform has no buttons of its own; not on a phone.
        if withSettings {
            ScreenAndSound(engine, hazeState: hazeState, onUse: { eventSink(.showControls(nowPlaying.controls)) },
                           modifier: Modifier.empty.align(.centerStart))
        }
        // Playback settings (version, audio, subtitles, stream), at the far end.
        if withSettings {
            PlaybackSettingsButton(hazeState: hazeState, onClick: onSettings,
                                   modifier: Modifier.empty.align(.centerEnd).focusRequester(focusMap.requester(.settings)))
        }
    }
    // Again when rewinding goes off: the focused button may be one that just went.
    LaunchedEffect(nowPlaying.controls == .all, nowPlaying.rewindAllowed) { _ in
        if nowPlaying.controls == .all { _ = await focusMap.requester(.playPause).requestWhenReady() }
    }
}

/// Tells the presenter when the player pauses or plays, reaches the end, and leaves it again, and moves on from a stream that fails or
/// plays with no sound (audio this box can't decode or pass on, e.g. DTS to Bluetooth headphones): the next way of playing it.
@Composable
private func TellPlayback(_ nowPlaying: NowPlaying, eventSink: @escaping (PlayerEvent) -> Void) {
    let engine = nowPlaying.player.controller.engine
    let status = remember(ObjectIdentifier(engine)) { derivedStateOf { engine.status } }.value
    let tracks = remember(ObjectIdentifier(engine)) { derivedStateOf { engine.tracks } }.value
    let before = remember(ObjectIdentifier(engine)) { mutableStateOf(VideoStatus.idle) }
    let send = rememberUpdatedState(eventSink)
    let options = rememberUpdatedState(nowPlaying.streamOptions)
    let hasAudio = nowPlaying.settings[.audio] != nil
    let trouble = remember(ObjectIdentifier(engine)) { derivedStateOf { engine.trouble } }.value

    LaunchedEffect(trouble) { _ in
        if let trouble { send.value(.streamTrouble(trouble)) }
    }
    LaunchedEffect(status) { _ in
        for event in playbackEvents(from: before.value, to: status) { send.value(event) }
        before.value = status
    }
    let silent = tracks.contains { $0.kind == .video } && !tracks.contains { $0.kind == .audio }
    let opened = nowPlaying.player.controller.opened
    LaunchedEffect(status, silent, opened) { _ in
        if let event = fallBack(status: status, tracks: tracks, hasAudio: hasAudio, options: options.value) { send.value(event) }
    }
}

/// A directly played file has every track: play the picked ones (a transcode has only those). Applied when the player knows the tracks, and
/// again whenever the picks change.
@Composable
private func ApplyTrackPicks(_ nowPlaying: NowPlaying) {
    let engine = nowPlaying.player.controller.engine
    let tracks = remember(ObjectIdentifier(engine)) { derivedStateOf { engine.tracks } }.value
    let selection = nowPlaying.stream.method != .directPlay ? nil : TrackSelection.of(
        tracks, fileAudio: nowPlaying.fileAudio, fileSubtitles: nowPlaying.fileSubtitles,
        audioPosition: nowPlaying.audioPosition, subtitlePosition: nowPlaying.subtitlePosition,
        sidecarId: nowPlaying.sidecarSubtitle?.id, subtitlesOff: nowPlaying.subtitlesOff)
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

/// A phone's player fills the screen: no system bars, and the phone turned to the video's way up once its size is known.
@Composable
private func FullScreenWhileShown(_ engine: any VideoEngine) {
    let library = engine as? LibraryVideoEngine
    let sized = remember(ObjectIdentifier(engine)) { derivedStateOf { (library?.player.snapshot.value.videoWidth ?? 0) > 0 } }.value
    LaunchedEffect(ObjectIdentifier(engine), sized) { _ in
        if sized { library?.player.setFullScreen(true) }
    }
}

/// The title, and the version / audio / subtitles under it. Strings only, so it skips while playing.
@Composable
private func TitleBlock(_ title: String, _ picks: String, modifier: Modifier) {
    let typography = LocalAppTypography.current
    Column(modifier, verticalArrangement: .spacedBy(6)) {
        BasicText(title, style: typography.headlineMedium.copy(color: Color(0xFFFFFFFF)))
        BasicText(picks, style: typography.labelLarge.copy(color: Color(1, 1, 1, 0.8)))
    }
}

/// The tape running fast, VCR style: "▶▶ 3×", big white letters on a dark chip.
@Composable
private func TapeScanLabel(_ label: String, modifier: Modifier) {
    BasicText(label, modifier: modifier.background(Color(0, 0, 0, 0.55), shape: .rounded(10)).padding(horizontal: 16, vertical: 8),
              style: LocalAppTypography.current.headlineMedium.copy(color: Color(0xFFFFFFFF)))
}
