package gives.robert.lgtv.feature.player.impl

import gives.robert.lgtv.presenter.UiEvent
import gives.robert.lgtv.presenter.UiState
import gives.robert.lgtv.sdk.api.library.PlaybackEvent
import gives.robert.lgtv.sdk.api.library.PlaybackStream
import gives.robert.lgtv.ui.LoadingMessage
import gives.robert.lgtv.ui.playback.PlaybackChoices
import androidx.media3.common.Player

/**
 * The player. The screen shows one of: [nowPlaying] (ready to play), [error] (failed), or
 * [loadingMessage] (loading). Play / pause / seek and the clock are the video player's own (the
 * screen holds it), so nothing here changes while it plays.
 */
data class PlayerState(
    val loadingMessage: LoadingMessage? = null,
    val error: String? = null,
    val nowPlaying: NowPlaying? = null,
) : UiState

/**
 * What's playing, fixed once loaded: [title], [picks] ("4K HDR10 (HEVC) · English (DTS 5.1) ·
 * Subtitles off"), and its length, [duration] ("2:10:00"). The position isn't here: the clock
 * reads it from the player, so only the clock redraws as it plays.
 *
 * [stream]: what to give ExoPlayer: the URL and the headers to send with it (the token). Start
 * at [startMs]. Null if the server couldn't give one (then [PlayerState.error] says why).
 */
data class NowPlaying(
    val title: String,
    val picks: String,
    val duration: String?,
    val stream: PlaybackStream,
    val startMs: Long,
    val uri: String,
    /** The other ways to play it, best first, if [stream] fails (e.g. the server's transcode). */
    val fallbacks: List<PlaybackStream> = emptyList(),
    /** Its length in ms (for the timeline); null if the server doesn't say. */
    val durationMs: Long? = null,
    /** Where each chapter starts, in ms, in order (for next / previous chapter and the timeline's marks). */
    val chapterStartsMs: List<Long> = emptyList(),
    /** Every way the server can stream it, for the stream picker; [StreamOption.selected] is [stream]. */
    val streamOptions: List<StreamOption> = emptyList(),
    /** Picks a stream by its index in [streamOptions]: the player switches, keeping its place. */
    val onStreamSelected: (Int) -> Unit = {},
    /** Version, audio and subtitles, for the player's settings panel (same as the details page's). */
    val settings: PlaybackChoices = emptyMap(),
    /**
     * Where the picked tracks are inside the file, for a directly played file (the server sends
     * every track; the player picks): the audio track's place among the file's audio tracks, the
     * subtitles' among its subtitle tracks (null: not in the file, e.g. a separate subtitle file).
     */
    val audioPosition: Int? = null,
    val subtitlePosition: Int? = null,
    /** Subtitles off: the player shows none. */
    val subtitlesOff: Boolean = true,
    /** Plays the next episode (an episode with one after it); null otherwise. Next chapter does this. */
    val onNextEpisode: (() -> Unit)? = null,
    /** Plays the episode before (an episode with one before it); null otherwise. Previous chapter does this. */
    val onPreviousEpisode: (() -> Unit)? = null,
    /** Rewinding or fast forwarding, like a tape (shown as "▶▶ 3×"); null when playing normally. */
    val scan: TapeScan? = null,
    /** The bar's rewind / fast forward: each press 1.5×, 3×, 6×, then playing again. */
    val onRewind: () -> Unit = {},
    val onFastForward: () -> Unit = {},
    /** Play while the tape runs fast: back to playing normally. */
    val onPlayNormally: () -> Unit = {},
    /** The video player (made and released by the presenter): the screen draws it and drives its controls. */
    val player: Player,
    /** Where playback is (what happened, position ms, paused), for the server's resume point. */
    val onPlayback: (PlaybackEvent, Long, Boolean) -> Unit = { _, _, _ -> },
    /** It played to the end: the screen goes black with the controls up, then leaves (see [PlayerEvent.Ended]). */
    val ended: Boolean = false,
    val onEnded: () -> Unit = {},
    /** The playback panel opened or closed (it ended: leaving waits while it's open). */
    val onOptionsShown: (Boolean) -> Unit = {},
    /** "Report a bad ending", at this position (ms). */
    val onReportBadEnding: (Long) -> Unit = {},
    /** Said once a report is saved ("Thanks: reported"). */
    val notice: String? = null,
)

/** One way to stream it, as the picker shows it: [label] "Direct play", [detail] "MKV, as it is". */
data class StreamOption(val label: String, val detail: String, val selected: Boolean)

sealed interface PlayerEvent : UiEvent {
    /** The stream picker's choice: the index in [NowPlaying.streamOptions]. */
    data class StreamSelected(val index: Int) : PlayerEvent
    data class VersionSelected(val versionId: String) : PlayerEvent
    data class AudioSelected(val trackId: String) : PlayerEvent

    /** Null turns subtitles off. */
    data class SubtitleSelected(val trackId: String?) : PlayerEvent

    /** Plays the episode after this one. */
    data object NextEpisode : PlayerEvent

    /** Plays the episode before this one. */
    data object PreviousEpisode : PlayerEvent

    /** Rewind or fast forward pressed: the next speed that way (see [TapeScan.after]). */
    data class TapePressed(val direction: TapeDirection) : PlayerEvent

    /** Play pressed while the tape runs fast. */
    data object PlayNormally : PlayerEvent

    /** Playback [event] at [positionMs] (see ReportPlayback). */
    data class Progress(val event: PlaybackEvent, val positionMs: Long, val paused: Boolean) : PlayerEvent

    /** It played to the end. */
    data object Ended : PlayerEvent

    /** The playback panel opened ([open]) or closed. */
    data class OptionsShown(val open: Boolean) : PlayerEvent

    /** "Report a bad ending", seen at [positionMs]. */
    data class ReportBadEnding(val positionMs: Long) : PlayerEvent
}
