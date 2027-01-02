import CorePresenter
import CoreUI
import CoreUILogic
import FeaturePlayerApi
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime
import SwiftMultiplatformVideo

/// Presentational only: the player. The video, and over it what's playing (top left), the clock and
/// the controls (bottom).
///
/// The video is below the app's drawing and shows through it (see `VideoSurface`), so the screen is
/// only black while there's no video (loading, error).
@Composable
public func PlayerScreen(
    screen: Screen<PlayerState, PlayerEvent>,
    onBack: @escaping () -> Void,
    modifier: Modifier = .empty,
) {
    let state = screen.state
    // The glass's blur source while there's no video (the board while loading). The video itself
    // can't be blurred.
    let hazeState = remember { HazeState() }
    Box(modifier.fillMaxSize()) {
        if state.nowPlaying == nil {
            Box(Modifier.empty.fillMaxSize().background(Color(0xFF00_0000)).hazeSource(hazeState)) {
            }
        }
        if let nowPlaying = state.nowPlaying {
            PlayerContent(
                nowPlaying,
                eventSink: { screen.eventSink($0) },
                hazeState: hazeState,
                onBack: onBack,
            )
        } else if let error = state.error, state.canRetry {
            PlaybackStopped(
                "Couldn't play: \(error)",
                hazeState: hazeState,
                onRetry: { screen.eventSink(.retry) },
            )
        } else if let error = state.error {
            ScreenError("Couldn't play: \(error)")
        } else if let loading = state.loadingMessage {
            PlaybackStarting(loading, hazeState: hazeState)
        }
        // With a picture, Back is one of the controls.
        if state.nowPlaying == nil {
            CornerBackButton(hazeState: hazeState, onClick: onBack, inPhoneStyle: true)
        }
    }
}

/// The video, and over it the title and picks at the top, the timeline and controls below.
@Composable
private func PlayerContent(
    _ nowPlaying: NowPlaying,
    eventSink: @escaping (PlayerEvent) -> Void,
    hazeState: HazeState,
    onBack: @escaping () -> Void,
) {
    let engine = nowPlaying.player.controller.engine
    let controls = nowPlaying.controls
    let send = rememberUpdatedState(eventSink)
    // The open playback panel (settings, a setting's options, the stream picker), if any.
    let sheet = remember { mutableStateOf(PlayerSheet?.none) }
    // How much of the bottom the controls take, for the subtitles to stay above them.
    let controlsHeight = remember { mutableStateOf(CGFloat(0)) }
    // How much of the top the title takes, for the stats to stay below it.
    let titleHeight = remember { mutableStateOf(CGFloat(0)) }

    ActsOnPlayback(nowPlaying, eventSink: eventSink, send: send, sheetOpen: sheet.value != nil)
    let keys = keysOver(nowPlaying, engine: engine, send: { send.value($0) })

    // Black round the picture: the surface only clears where the video is.
    Box(Modifier.empty.fillMaxSize().background(Color(0xFF00_0000)).then(keys)) {
        PlayingPicture(engine, ended: nowPlaying.ended)
        PictureInput(engine, shown: controls != .hidden, send: { send.value($0) })
        StatsOver(
            nowPlaying,
            titleHeight: titleHeight.readOnly,
            onClose: { send.value(.statsShown(false)) },
        )
        SubtitlesOver(nowPlaying, controlsHeight: controlsHeight.readOnly)
        BufferingSign(nowPlaying, hazeState: hazeState)
        TapeCorner(nowPlaying, modifier: Modifier.empty.align(.topEnd))
        FadingControls(
            nowPlaying,
            eventSink: eventSink,
            hazeState: hazeState,
            onSettings: { sheet.value = .settings },
            onControlsHeight: { controlsHeight.value = $0 },
            onTitleHeight: { titleHeight.value = $0 },
            onBack: onBack,
        )
        // Over the controls: it must not be missed.
        WantsAClick(engine, hazeState: hazeState)
    }

    PlayerSheets(
        sheet.value,
        nowPlaying: nowPlaying,
        eventSink: eventSink,
        onShow: { sheet.value = $0 },
        position: { nowPlaying.player.controller.positionMs },
    )
}

/// What goes on beside the picture: telling the presenter, the tracks, the screen and BACK.
@Composable
private func ActsOnPlayback(
    _ nowPlaying: NowPlaying,
    eventSink: @escaping (PlayerEvent) -> Void,
    send: UpdatedRef<(PlayerEvent) -> Void>,
    sheetOpen: Bool,
) {
    let engine = nowPlaying.player.controller.engine
    TellPlayback(nowPlaying, eventSink: eventSink)
    ApplyTrackPicks(nowPlaying)
    FullScreenWhileShown(engine)
    WatchStats(engine, nowPlaying.stats != nil || sheetOpen)
    // Leaving after the end waits while the playback panel is open.
    LaunchedEffect(sheetOpen) { _ in send.value(.optionsShown(sheetOpen)) }
    // BACK hides the controls first; with none up (or at the end) it leaves.
    BackHandler(enabled: nowPlaying.controls != .hidden && !nowPlaying.ended) {
        send.value(.hideControls)
    }
}

/// Under the controls and over the stats, always shown (the video's surface draws no subtitles
/// itself).
@Composable
private func SubtitlesOver(_ nowPlaying: NowPlaying, controlsHeight: ReadState<CGFloat>) {
    PlayerSubtitles(
        engine: nowPlaying.player.controller.engine,
        controlsShown: nowPlaying.controls != .hidden,
        controlsHeight: controlsHeight,
        modifier: Modifier.empty.fillMaxSize(),
    )
}

/// The tape running fast: "▶▶ 3×" in the corner, controls up or not (like a VCR's screen).
@Composable
private func TapeCorner(_ nowPlaying: NowPlaying, modifier: Modifier = .empty) {
    if let scan = nowPlaying.scan {
        TapeScanLabel(
            scan.label,
            modifier: modifier.safeDrawingPadding().padding(screenSidePadding()),
        )
    }
}

@Composable
private func PlayingPicture(_ engine: any VideoEngine, ended: Bool) {
    if let library = engine as? LibraryVideoEngine {
        VideoSurface(engine: library.player, modifier: Modifier.empty.fillMaxSize())
    }
    // Ended: black over the last frame, under the controls.
    if ended { Box(Modifier.empty.fillMaxSize().background(Color(0xFF00_0000))) {} }
}

/// The stats panel, while it's asked for.
@Composable
private func StatsOver(
    _ nowPlaying: NowPlaying,
    titleHeight: ReadState<CGFloat>,
    onClose: @escaping () -> Void,
) {
    if let facts = nowPlaying.stats {
        // Under the buttons of a Mac's window too, which stay when the controls go.
        StatsPanel(
            facts,
            engine: nowPlaying.player.controller.engine,
            top: max(
                nowPlaying.controls != .hidden ? titleHeight.value + 8 : 16,
                windowButtonsInset().top,
            ),
            onClose: onClose,
        )
    }
}

/// Only a fade: the controls are a layer over the whole picture, so growing in from a corner reads
/// as a slide.
@Composable
private func FadingControls(
    _ nowPlaying: NowPlaying,
    eventSink: @escaping (PlayerEvent) -> Void,
    hazeState: HazeState,
    onSettings: @escaping () -> Void,
    onControlsHeight: @escaping (CGFloat) -> Void,
    onTitleHeight: @escaping (CGFloat) -> Void,
    onBack: @escaping () -> Void,
) {
    AnimatedVisibility(
        nowPlaying.controls != .hidden,
        modifier: Modifier.empty.fillMaxSize(),
        enter: fadeIn(),
        exit: fadeOut(),
    ) { _ in
        ControlsOverVideo(
            nowPlaying,
            eventSink: eventSink,
            hazeState: hazeState,
            onSettings: onSettings,
            onControlsHeight: onControlsHeight,
            onTitleHeight: onTitleHeight,
            onBack: onBack,
        )
    }
}

/// What the keys do over the picture.
@Composable
private func keysOver(
    _ nowPlaying: NowPlaying,
    engine: any VideoEngine,
    send: @escaping (PlayerEvent) -> Void,
) -> Modifier {
    let scanning = nowPlaying.scan != nil
    return playbackKeys(
        nowPlaying.controls,
        actions: PlayerKeyActions(
            show: { send(.showControls($0)) },
            hide: { send(.hideControls) },
            seek: { send(.skip(forward: $0)) },
            seekEnded: { send(.skipEnded) },
            playPause: { send(.playPause) },
            // While the tape runs, either stops it.
            play: { if scanning || !engine.playWhenReady { send(.playPause) } },
            pause: { if scanning || engine.playWhenReady { send(.playPause) } },
        ),
    )
}

/// A tap (or a click) on the picture shows the controls, and another hides them.
@Composable
func TapToShowControls(shown: Bool, onTap: @escaping (_ wasShown: Bool) -> Void) {
    let wasShown = rememberUpdatedState(shown)
    let tap = rememberUpdatedState(onTap)
    Box(
        Modifier.empty.fillMaxSize()
            .pointerInput(true) { scope in
                try await scope.detectTapGestures(onTap: { _ in tap.value(wasShown.value) })
            }
    ) {}
}
