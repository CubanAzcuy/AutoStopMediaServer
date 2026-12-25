package gives.robert.lgtv.feature.player.impl

import android.view.SurfaceView
import androidx.activity.compose.LocalOnBackPressedDispatcherOwner
import androidx.annotation.OptIn
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.background
import androidx.compose.foundation.focusable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.compose.ui.window.Popup
import androidx.compose.ui.window.PopupProperties
import androidx.media3.common.Player
import androidx.media3.common.VideoSize
import androidx.media3.common.util.UnstableApi
import androidx.media3.ui.compose.state.rememberPlayPauseButtonState
import androidx.tv.material3.MaterialTheme
import androidx.tv.material3.Text
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.presenter.Screen
import gives.robert.lgtv.sdk.api.library.PlayMethod
import gives.robert.lgtv.ui.FocusMap
import gives.robert.lgtv.ui.ScreenError
import gives.robert.lgtv.ui.ScreenLoading
import gives.robert.lgtv.ui.glass.GlassButton
import gives.robert.lgtv.ui.glass.PlaybackBar
import gives.robert.lgtv.ui.glass.hazeSource

private val Edge = 48.dp

/**
 * Presentational only: the player. The video, and over it what's playing (top left), the clock
 * and the controls (bottom).
 *
 * The video is on a SurfaceView behind the UI (see VideoSurface): nothing may paint over it, so
 * the screen is only black while there's no video (loading, error).
 */
@Composable
fun PlayerScreen(screen: Screen<PlayerState, PlayerEvent>, modifier: Modifier = Modifier) {
    val state = screen.state
    // The glass's blur source while there's no video (the board while loading). The video itself
    // can't be blurred: it isn't drawn in the window, so the controls over it are tint only.
    val hazeState = remember { HazeState() }
    Box(modifier.fillMaxSize()) {
        val nowPlaying = state.nowPlaying
        if (nowPlaying == null) {
            Box(
                Modifier
                    .fillMaxSize()
                    .background(Color.Black)
                    .hazeSource(hazeState)
            )
        }
        val error = state.error
        val loading = state.loadingMessage
        when {
            nowPlaying != null -> PlayerContent(nowPlaying, screen.eventSink, hazeState)
            error != null && state.canRetry -> PlaybackStopped("Couldn't play: $error", hazeState, onRetry = { screen.eventSink(PlayerEvent.Retry) })
            error != null -> ScreenError("Couldn't play: $error")
            loading != null -> ScreenLoading(loading, hazeState)
        }
    }
}

/** Playback failed part way: why, and OK to try the same stream again. */
@Composable
private fun BoxScope.PlaybackStopped(message: String, hazeState: HazeState, onRetry: () -> Unit) {
    val retry = remember { FocusRequester() }
    ScreenError(message)
    GlassButton(
        label = "Retry",
        hazeState = hazeState,
        onClick = onRetry,
        modifier = Modifier.align(Alignment.BottomCenter).padding(bottom = Edge * 3).focusRequester(retry),
    )
    LaunchedEffect(Unit) {
        withFrameNanos { }
        retry.requestFocus()
    }
}

/** The video, and over it the title and picks at the top, the timeline and controls below. */
@OptIn(UnstableApi::class)
@Composable
private fun BoxScope.PlayerContent(nowPlaying: NowPlaying, eventSink: (PlayerEvent) -> Unit, hazeState: HazeState) {
    val focusMap = remember { FocusMap() }
    // The presenter's video player (it makes, feeds and releases it).
    val exoPlayer = nowPlaying.player
    val playPauseState = rememberPlayPauseButtonState(exoPlayer)
    val controls = nowPlaying.controls
    // The buttons, or only the title and time; kept as it was while the controls fade out.
    var withButtons by remember { mutableStateOf(false) }
    SideEffect(controls) { if (controls != ControlsShown.HIDDEN) withButtons = controls == ControlsShown.ALL }
    val playPause = {
        when {
            nowPlaying.scan != null -> eventSink(PlayerEvent.PlayNormally)
            // Media3 would start again from the beginning, which is going back: the presenter's to allow.
            nowPlaying.ended -> eventSink(PlayerEvent.PlayAgain)
            else -> playPauseState.onClick()
        }
    }
    val back = LocalOnBackPressedDispatcherOwner.current?.onBackPressedDispatcher
    // The player's position, for the timeline (read only where it's drawn).
    val position = rememberPlayerPosition(exoPlayer)
    // The open playback panel (settings, a setting's options, the stream picker), if any.
    var sheet by remember { mutableStateOf<PlayerSheet?>(null) }

    VideoSurface(exoPlayer, Modifier.fillMaxSize())
    TellPlayback(exoPlayer, eventSink)
    KeepScreenOnWhilePlaying(exoPlayer)
    // Leaving after the end waits while the playback panel is open.
    SideEffect(sheet != null) { eventSink(PlayerEvent.OptionsShown(open = sheet != null)) }

    // Over the video: in its own window (see Overlay), the only thing that can sit above it.
    Overlay(
        // BACK hides the controls first; with none up (or at the end) it leaves.
        onBack = {
            if (controls != ControlsShown.HIDDEN && !nowPlaying.ended) eventSink(PlayerEvent.HideControls) else back?.onBackPressed()
        },
    ) {
        Box(
            Modifier
                .fillMaxSize()
                .playbackKeys(
                    controls,
                    onShow = { shown -> eventSink(PlayerEvent.ShowControls(shown)) },
                    onHide = { eventSink(PlayerEvent.HideControls) },
                    onSeek = { forward -> eventSink(PlayerEvent.Skip(forward)) },
                    onPlayPause = playPause,
                )
        ) {
            // Ended: black over the last frame, under the controls.
            if (nowPlaying.ended) Box(Modifier.fillMaxSize().background(Color.Black))
            // Under the controls, always shown (the video's surface draws no subtitles itself).
            PlayerSubtitles(exoPlayer, Modifier.fillMaxSize())
            // The tape running fast: "▶▶ 3×" in the corner, controls up or not (like a VCR's screen).
            nowPlaying.scan?.let { scan -> TapeScanLabel(scan.label, Modifier.align(Alignment.TopEnd).padding(Edge)) }
            AnimatedVisibility(modifier = Modifier.fillMaxSize(), visible = controls != ControlsShown.HIDDEN) {
                // Its own Box: AnimatedVisibility's layout ignores align() (it stacked everything
                // at the top); in here, align() places the title top-left and the controls at the bottom.
                Box(Modifier.fillMaxSize()) {
                    TitleBlock(
                        nowPlaying.title,
                        listOfNotNull(nowPlaying.picks, nowPlaying.notice).joinToString("\n"),
                        Modifier
                            .align(Alignment.TopStart)
                            .padding(Edge)
                    )
                    Column(
                        Modifier
                            .align(Alignment.BottomCenter)
                            .fillMaxWidth()
                            .padding(start = Edge, end = Edge, bottom = Edge),
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(16.dp),
                    ) {
                        // The time so far and the length: one view (see PlaybackTime).
                        PlaybackTime(position = { position.value }, durationMs = nowPlaying.durationMs)
                        if (withButtons) {
                            Box(Modifier.fillMaxWidth()) {
                                val chapters = nowPlaying.chapterStartsMs
                                PlaybackBar(
                                    hazeState = hazeState,
                                    // Like a tape: each press 1.5×, 3×, 6×, then playing again; play stops it.
                                    onPrevious = ({ eventSink(PlayerEvent.TapePressed(TapeDirection.REWIND)) }).takeIf { nowPlaying.rewindAllowed },
                                    onPlayPause = playPause,
                                    onNext = { eventSink(PlayerEvent.TapePressed(TapeDirection.FAST_FORWARD)) },
                                    isPlaying = nowPlaying.scan == null && !playPauseState.showPlay,
                                    focusMap = focusMap,
                                    // An episode: previous goes to the episode before; a movie: its previous chapter.
                                    onPreviousChapter = if (nowPlaying.hasPreviousEpisode) ({ eventSink(PlayerEvent.PreviousEpisode) })
                                        else ({ eventSink(PlayerEvent.PreviousChapter) }).takeIf { chapters.isNotEmpty() && nowPlaying.rewindAllowed },
                                    // An episode: next goes to the next episode; a movie: its next chapter.
                                    onNextChapter = if (nowPlaying.hasNextEpisode) ({ eventSink(PlayerEvent.NextEpisode) })
                                        else ({ exoPlayer.seekToNextChapter(chapters) }).takeIf { chapters.isNotEmpty() },
                                    modifier = Modifier.align(Alignment.Center),
                                )
                                // Playback settings (version, audio, subtitles, stream), at the far end.
                                PlaybackSettingsButton(
                                    hazeState = hazeState,
                                    onClick = { sheet = PlayerSheet.Settings },
                                    modifier = Modifier.align(Alignment.CenterEnd).focusRequester(focusMap.get("stream_button")),
                                )
                            }
                            // Again when rewinding goes off: the focused button may be one that just went.
                            LaunchedEffect(controls == ControlsShown.ALL, nowPlaying.rewindAllowed) {
                                if (controls == ControlsShown.ALL) {
                                    withFrameNanos { } // Wait for layout/placement pass to complete
                                    focusMap.requestFocus("play_pause_button")
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    PlayerSheets(sheet, nowPlaying, eventSink, onShow = { sheet = it }, position = { exoPlayer.currentPosition })

    // A directly played file has every track: play the picked ones (a transcode has only those).
    ApplyTrackPicks(
        exoPlayer,
        audioPosition = nowPlaying.audioPosition,
        subtitlePosition = nowPlaying.subtitlePosition,
        sidecarId = nowPlaying.sidecarSubtitle?.id,
        subtitlesOff = nowPlaying.subtitlesOff,
        enabled = nowPlaying.stream.method == PlayMethod.DIRECT_PLAY,
    )

    // A stream that fails, or plays with no sound (audio this box can't decode or pass on, e.g.
    // DTS to Bluetooth headphones): the next way of playing it (the server's stream).
    FallBackWhenUnplayable(
        exoPlayer,
        nowPlaying.streamOptions,
        onStreamSelected = { index -> eventSink(PlayerEvent.StreamSelected(index)) },
        onFailed = { errorCode -> eventSink(PlayerEvent.PlaybackFailed(errorCode)) },
    )
}

/**
 * Keeps the TV from going to its screensaver while [player] is playing (paused, it may). The
 * video is on a plain SurfaceView, which doesn't do this itself (Media3's PlayerView would).
 */
@Composable
private fun KeepScreenOnWhilePlaying(player: Player) {
    val view = LocalView.current
    DisposableEffect(player, view) {
        val listener = object : Player.Listener {
            override fun onIsPlayingChanged(isPlaying: Boolean) {
                view.keepScreenOn = isPlaying
            }
        }
        view.keepScreenOn = player.isPlaying
        player.addListener(listener)
        onDispose {
            player.removeListener(listener)
            view.keepScreenOn = false
        }
    }
}

/** Tells the presenter when [player] pauses or plays, reaches the end, and leaves it again. */
@Composable
private fun TellPlayback(player: Player, eventSink: (PlayerEvent) -> Unit) {
    val send by rememberUpdatedState(eventSink)
    DisposableEffect(player) {
        val listener = object : Player.Listener {
            override fun onPlaybackStateChanged(playbackState: Int) {
                when (playbackState) {
                    Player.STATE_ENDED -> send(PlayerEvent.Ended)
                    Player.STATE_BUFFERING, Player.STATE_READY -> send(PlayerEvent.Replaying)
                }
            }

            override fun onPlayWhenReadyChanged(playWhenReady: Boolean, reason: Int) = send(PlayerEvent.PausedChanged(!playWhenReady))
        }
        player.addListener(listener)
        onDispose { player.removeListener(listener) }
    }
}

/**
 * [player]'s video on a SurfaceView (only a SurfaceView keeps HDR and Dolby Vision: the video goes
 * straight to the display), as large as fits in this box at the video's own shape, centred on
 * black (a 4:3 or anamorphic video isn't stretched to the screen).
 *
 * On top of the app's window (setZOrderOnTop): behind it (a SurfaceView's default), the app's own
 * drawing covered it on the SHIELD (a grey or black box, flickering as the UI redrew). On top,
 * nothing in the app's window can cover it; what goes over the video is in [Overlay].
 */
@Composable
private fun VideoSurface(player: Player, modifier: Modifier = Modifier) {
    val shape = rememberVideoShape(player)
    Box(modifier.background(Color.Black), contentAlignment = Alignment.Center) {
        AndroidView(
            factory = { context ->
                SurfaceView(context).apply {
                    isFocusable = true
                    setZOrderOnTop(true)
                }
            },
            update = { view -> player.setVideoSurfaceView(view) },
            onRelease = { view -> player.clearVideoSurfaceView(view) },
            modifier = if (shape != null) Modifier.aspectRatio(shape) else Modifier.fillMaxSize(),
        )
    }
}

/**
 * The shape (width / height) [player]'s video is shown at: its size times its pixels' own shape;
 * null until the size is known.
 */
@Composable
private fun rememberVideoShape(player: Player): Float? {
    var shape by remember(player) { mutableStateOf(player.videoSize.shape()) }
    DisposableEffect(player) {
        val listener = object : Player.Listener {
            override fun onVideoSizeChanged(videoSize: VideoSize) {
                shape = videoSize.shape()
            }
        }
        player.addListener(listener)
        onDispose { player.removeListener(listener) }
    }
    return shape
}

/** Width over height as shown (pixels needn't be square); null when not known yet. */
private fun VideoSize.shape(): Float? =
    if (width == 0 || height == 0) null else width * pixelWidthHeightRatio / height

/**
 * Full-screen [content] over the video, in a window of its own (a Popup): the video is on top of
 * the app's window, and only another window goes above it. It takes focus, so the D-pad reaches
 * the controls; BACK calls [onBack].
 */
@Composable
private fun Overlay(onBack: () -> Unit, content: @Composable () -> Unit) {
    Popup(
        onDismissRequest = onBack,
        properties = PopupProperties(focusable = true),
    ) {
        content()
    }
}

/** The title, and the version / audio / subtitles under it. Strings only, so it skips while playing. */
@Composable
private fun TitleBlock(title: String, picks: String, modifier: Modifier) {
    Column(modifier, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Text(title, style = MaterialTheme.typography.headlineMedium, color = Color.White)
        Text(
            picks,
            style = MaterialTheme.typography.labelLarge,
            color = Color.White.copy(alpha = 0.8f)
        )
    }
}

/** The tape running fast, VCR style: "▶▶ 3×", big white letters on a dark chip. */
@Composable
private fun TapeScanLabel(label: String, modifier: Modifier) {
    Text(
        label,
        style = MaterialTheme.typography.headlineMedium,
        color = Color.White,
        modifier = modifier
            .background(Color.Black.copy(alpha = 0.55f), RoundedCornerShape(10.dp))
            .padding(horizontal = 16.dp, vertical = 8.dp),
    )
}

/**
 * The remote over the video. With the buttons hidden: LEFT / RIGHT seek and show the time, OK and
 * play / pause toggle and show the buttons, UP / DOWN show them. With them up, keys move and press
 * them as usual, each keeping them up a while longer, and UP / DOWN hide them. Takes focus while
 * the buttons are hidden, so keys don't get lost.
 */
@Composable
private fun Modifier.playbackKeys(
    controls: ControlsShown,
    onShow: (ControlsShown) -> Unit,
    onHide: () -> Unit,
    onSeek: (forward: Boolean) -> Unit,
    onPlayPause: () -> Unit,
): Modifier {
    val root = remember { FocusRequester() }
    // A key used here: its repeats and release are too, or the button that gets focus would take them.
    var used by remember { mutableStateOf<Key?>(null) }

    LaunchedEffect(controls) {
        if (controls != ControlsShown.ALL) root.requestFocus()
    }

    return this
        .focusRequester(root)
        .focusable()
        .onPreviewKeyEvent { keyEvent ->
            val pressed = keyEvent.key
            when {
                pressed == Key.Back -> false
                keyEvent.type != KeyEventType.KeyDown -> (pressed == used).also { if (it) used = null }
                controls == ControlsShown.ALL && pressed == used && keyEvent.nativeKeyEvent.repeatCount > 0 -> true
                controls == ControlsShown.ALL -> {
                    used = null
                    if (pressed == Key.DirectionUp || pressed == Key.DirectionDown) onHide() else onShow(ControlsShown.ALL)
                    false
                }
                else -> {
                    val handled = when (pressed) {
                        Key.DirectionLeft, Key.DirectionRight -> {
                            onSeek(pressed == Key.DirectionRight)
                            onShow(ControlsShown.TIMELINE)
                            true
                        }
                        Key.DirectionCenter, Key.Enter, Key.NumPadEnter, Key.MediaPlayPause -> {
                            onPlayPause()
                            onShow(ControlsShown.ALL)
                            true
                        }
                        Key.DirectionUp, Key.DirectionDown -> {
                            onShow(ControlsShown.ALL)
                            true
                        }
                        else -> false
                    }
                    if (handled) used = pressed
                    handled
                }
            }
        }
}
