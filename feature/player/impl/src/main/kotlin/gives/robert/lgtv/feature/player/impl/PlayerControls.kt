package gives.robert.lgtv.feature.player.impl

import androidx.annotation.OptIn
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.media3.common.C
import androidx.media3.common.Player
import androidx.media3.common.TrackSelectionOverride
import androidx.media3.common.Tracks
import androidx.media3.common.util.UnstableApi
import androidx.tv.material3.Icon
import androidx.tv.material3.MaterialTheme
import androidx.tv.material3.Text
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.sdk.api.library.PlaybackEvent
import gives.robert.lgtv.sdk.api.library.PlaybackStream
import gives.robert.lgtv.ui.R
import gives.robert.lgtv.ui.format.clock
import gives.robert.lgtv.ui.glass.CircleGlassButton
import gives.robert.lgtv.ui.glass.GlassSheet
import gives.robert.lgtv.ui.glass.LocalGlassColors
import gives.robert.lgtv.ui.playback.PlaybackOptionsSheet
import gives.robert.lgtv.ui.playback.PlaybackSetting
import gives.robert.lgtv.ui.playback.PlaybackSummary
import kotlin.time.Duration.Companion.milliseconds
import kotlinx.coroutines.delay

/** How often a playing video's position goes to the server. */
private const val REPORT_EVERY_MS = 10_000L

/** How often to check whether a new stream is ready, before its first report. */
private const val READY_POLL_MS = 500L

// The player's controls that aren't the PlaybackBar: the timeline, the stream picker, and moving
// between chapters.

private const val POSITION_TICK_MS = 500L

/** Next chapter skips one starting within this of now (it's the one just jumped to). */
private const val CHAPTER_GRACE_MS = 1_000L

/** Previous chapter restarts this one if more than this into it. */
private const val RESTART_CHAPTER_MS = 3_000L

/**
 * The player's position in ms, read twice a second. Hand it on as a lambda (`{ position.value }`)
 * and read it only where it's drawn, so only that redraws as the video plays.
 */
@Composable
fun rememberPlayerPosition(player: Player): State<Long> = produceState(player.currentPosition, player) {
    while (true) {
        value = player.currentPosition
        delay(POSITION_TICK_MS)
    }
}

/**
 * The time, one view: "0:42:10 / 2:10:39", the time so far and the length. [position] is read
 * only here, so playing redraws just this text.
 */
@Composable
fun PlaybackTime(position: () -> Long, durationMs: Long?, modifier: Modifier = Modifier) {
    val now = position().milliseconds.clock()
    Text(
        if (durationMs != null) "$now / ${durationMs.milliseconds.clock()}" else now,
        style = MaterialTheme.typography.labelLarge,
        color = Color.White,
        modifier = modifier,
    )
}

/** Opens the playback settings (version, audio, subtitles, stream); goes at the far end of the controls. */
@Composable
fun PlaybackSettingsButton(hazeState: HazeState, onClick: () -> Unit, modifier: Modifier = Modifier) {
    CircleGlassButton(label = "Playback", hazeState = hazeState, onClick = onClick, modifier = modifier, labelBeforeIcon = true) {
        Icon(painterResource(R.drawable.ic_streams), contentDescription = null, tint = LocalGlassColors.current.onGlass, modifier = Modifier.size(20.dp))
    }
}

/**
 * The ways the server can stream this ([options]: direct play, remux, transcode), the playing one
 * ticked and focused first. OK picks one and closes ([onPick] gets its index); BACK closes.
 */
@Composable
fun StreamPickerSheet(options: List<StreamOption>, onPick: (Int) -> Unit, onDismiss: () -> Unit) {
    GlassSheet(onDismiss) {
        val ink = LocalGlassColors.current.onGlass
        Text("Stream", style = MaterialTheme.typography.headlineSmall, color = ink)
        Spacer(Modifier.height(16.dp))
        val picked = remember { FocusRequester() }
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            options.forEachIndexed { index, option ->
                StreamLine(
                    option,
                    onClick = {
                        onPick(index)
                        onDismiss()
                    },
                    modifier = if (option.selected) Modifier.focusRequester(picked) else Modifier,
                )
            }
        }
        SideEffect(Unit) { runCatching { picked.requestFocus() } }
    }
}

/** One option: its name and how it's sent, a tick if it's playing. White with black text when focused. */
@Composable
private fun StreamLine(option: StreamOption, onClick: () -> Unit, modifier: Modifier = Modifier) {
    var focused by remember { mutableStateOf(false) }
    val ink = if (focused) Color.Black else LocalGlassColors.current.onGlass
    Row(
        modifier
            .fillMaxWidth()
            .onFocusChanged { focused = it.isFocused }
            .clickable(onClick = onClick)
            .background(if (focused) Color.White else Color.Transparent, RoundedCornerShape(12.dp))
            .padding(horizontal = 14.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(option.label, style = MaterialTheme.typography.labelLarge, color = ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(option.detail, style = MaterialTheme.typography.bodySmall, color = ink.copy(alpha = 0.75f), maxLines = 1)
        }
        if (option.selected) Text("✓", style = MaterialTheme.typography.labelLarge, color = ink)
    }
}

/** To the next chapter's start, if there's one after where it's playing. */
fun Player.seekToNextChapter(chapterStartsMs: List<Long>) {
    val now = currentPosition
    chapterStartsMs.firstOrNull { it > now + CHAPTER_GRACE_MS }?.let { seekTo(it) }
}

/**
 * To this chapter's start; or, if it's only just started (under 3 s in), to the one before, like
 * a CD player's back button.
 */
fun Player.seekToPreviousChapter(chapterStartsMs: List<Long>) {
    val now = currentPosition
    val current = chapterStartsMs.lastOrNull { it <= now } ?: 0L
    val target = if (now - current > RESTART_CHAPTER_MS) current else chapterStartsMs.lastOrNull { it < current } ?: 0L
    seekTo(target)
}

/** Which playback panel is open in the player. */
sealed interface PlayerSheet {
    /** Version, audio, subtitles and stream, each with its current pick. */
    data object Settings : PlayerSheet

    /** One of version / audio / subtitles' options. */
    data class Choose(val setting: PlaybackSetting) : PlayerSheet

    /** The ways the server can stream it. */
    data object Stream : PlayerSheet
}

/**
 * The open playback panel, if any ([sheet]), and moving between them: the settings list opens a
 * setting's options or the stream picker; picking closes. Each is its own window (GlassSheet),
 * above the video.
 */
@Composable
fun PlayerSheets(sheet: PlayerSheet?, nowPlaying: NowPlaying, eventSink: (PlayerEvent) -> Unit, onShow: (PlayerSheet?) -> Unit, position: () -> Long) {
    when (sheet) {
        null -> Unit
        PlayerSheet.Settings -> PlaybackSettingsSheet(
            nowPlaying,
            onOpen = { onShow(PlayerSheet.Choose(it)) },
            onOpenStream = { onShow(PlayerSheet.Stream) },
            onReportBadEnding = {
                eventSink(PlayerEvent.ReportBadEnding(position()))
                onShow(null)
            },
            onDismiss = { onShow(null) },
        )
        is PlayerSheet.Choose -> PlaybackOptionsSheet(
            sheet.setting,
            nowPlaying.settings,
            onSelect = { id -> eventSink(PlayerEvent.OptionPicked(sheet.setting, id)) },
            onDismiss = { onShow(null) },
        )
        PlayerSheet.Stream -> StreamPickerSheet(nowPlaying.streamOptions, onPick = { index -> eventSink(PlayerEvent.StreamSelected(index)) }, onDismiss = { onShow(null) })
    }
}

/**
 * Version, audio and subtitles (as on the details page), then how it's streamed, then "Report a
 * bad ending". OK on a line opens its options (or reports); BACK closes.
 */
@Composable
private fun PlaybackSettingsSheet(
    nowPlaying: NowPlaying,
    onOpen: (PlaybackSetting) -> Unit,
    onOpenStream: () -> Unit,
    onReportBadEnding: () -> Unit,
    onDismiss: () -> Unit,
) {
    GlassSheet(onDismiss) {
        Text("Playback", style = MaterialTheme.typography.headlineSmall, color = LocalGlassColors.current.onGlass)
        Spacer(Modifier.height(16.dp))
        val first = remember { FocusRequester() }
        PlaybackSummary(nowPlaying.settings, onOpen = onOpen, modifier = Modifier.focusRequester(first))
        nowPlaying.streamOptions.firstOrNull { it.selected }?.let { playing ->
            StreamLine(
                StreamOption("Stream: ${playing.label}", playing.detail, selected = false),
                onClick = onOpenStream,
            )
        }
        StreamLine(
            StreamOption("Report a bad ending", "It stops too early, or runs on past the end", selected = false),
            onClick = onReportBadEnding,
        )
        SideEffect(Unit) { runCatching { first.requestFocus() } }
    }
}

/**
 * Plays the picked audio and subtitles in a directly played file: the server sends the whole
 * file, every track in it, and the player would play its own default otherwise. [audioPosition]
 * / [subtitlePosition]: the tracks' places among the file's audio / subtitle tracks. Applied
 * when the player knows the file's tracks, and again whenever the picks change.
 */
@OptIn(UnstableApi::class)
@Composable
fun ApplyTrackPicks(player: Player, audioPosition: Int?, subtitlePosition: Int?, subtitlesOff: Boolean, enabled: Boolean) {
    DisposableEffect(player, audioPosition, subtitlePosition, subtitlesOff, enabled) {
        if (!enabled) return@DisposableEffect onDispose { }
        val apply = { player.selectTracks(audioPosition, subtitlePosition, subtitlesOff) }
        val listener = object : Player.Listener {
            override fun onTracksChanged(tracks: Tracks) {
                if (!tracks.isEmpty) apply()
            }
        }
        if (!player.currentTracks.isEmpty) apply()
        player.addListener(listener)
        onDispose { player.removeListener(listener) }
    }
}

/** Selects the [audio]th audio track and the [subtitle]th subtitle track (or none, [off]). */
@OptIn(UnstableApi::class)
private fun Player.selectTracks(audio: Int?, subtitle: Int?, off: Boolean) {
    val groups = currentTracks.groups
    val audioGroups = groups.filter { it.type == C.TRACK_TYPE_AUDIO }
    val textGroups = groups.filter { it.type == C.TRACK_TYPE_TEXT }
    val params = trackSelectionParameters.buildUpon()
    audio?.let { audioGroups.getOrNull(it) }?.let { params.setOverrideForType(TrackSelectionOverride(it.mediaTrackGroup, 0)) }
    val text = subtitle?.let { textGroups.getOrNull(it) }
    if (off || text == null) {
        params.setTrackTypeDisabled(C.TRACK_TYPE_TEXT, true)
    } else {
        params.setTrackTypeDisabled(C.TRACK_TYPE_TEXT, false)
        params.setOverrideForType(TrackSelectionOverride(text.mediaTrackGroup, 0))
    }
    trackSelectionParameters = params.build()
}

/**
 * Tells the presenter where playback is, for the server's resume point: started (once the
 * [stream] is ready), every [REPORT_EVERY_MS] while it plays, on pause / play, and stopped when
 * the screen goes. A new [stream] starts again.
 */
@Composable
fun ReportPlayback(player: Player, stream: PlaybackStream, onPlayback: (PlaybackEvent, Long, Boolean) -> Unit) {
    val report by rememberUpdatedState(onPlayback)
    LaunchedEffect(player, stream) {
        while (player.playbackState != Player.STATE_READY) delay(READY_POLL_MS)
        report(PlaybackEvent.STARTED, player.currentPosition, !player.playWhenReady)
        while (true) {
            delay(REPORT_EVERY_MS)
            report(PlaybackEvent.PROGRESS, player.currentPosition, !player.playWhenReady)
        }
    }
    DisposableEffect(player) {
        val listener = object : Player.Listener {
            override fun onPlayWhenReadyChanged(playWhenReady: Boolean, reason: Int) {
                if (player.playbackState == Player.STATE_READY) report(PlaybackEvent.PROGRESS, player.currentPosition, !playWhenReady)
            }
        }
        player.addListener(listener)
        onDispose {
            player.removeListener(listener)
            report(PlaybackEvent.STOPPED, player.currentPosition, true)
        }
    }
}

