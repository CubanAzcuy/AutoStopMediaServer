package gives.robert.lgtv.feature.player.impl

import androidx.media3.common.Player
import gives.robert.lgtv.presenter.UiEvent
import gives.robert.lgtv.presenter.UiState
import gives.robert.lgtv.sdk.api.library.PlaybackStream
import gives.robert.lgtv.ui.LoadingMessage
import gives.robert.lgtv.ui.playback.PlaybackChoices
import gives.robert.lgtv.ui.playback.PlaybackSetting

/**
 * The player. The screen shows one of: [nowPlaying] (ready to play), [error] (failed), or
 * [loadingMessage] (loading). Play / pause / seek and the clock are the video player's own (the
 * screen holds it), so nothing here changes while it plays.
 */
data class PlayerState(
    val loadingMessage: LoadingMessage? = null,
    val error: String? = null,
    val nowPlaying: NowPlaying? = null,
    /** [error] is playback failing part way: the same stream can be tried again. */
    val canRetry: Boolean = false,
) : UiState

/** What's over the video: nothing, the title and the time (while seeking), or those and the buttons. */
enum class ControlsShown { HIDDEN, TIMELINE, ALL }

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
    /** The picked subtitles kept in their own file, added to a directly played [stream]; null otherwise. */
    val sidecarSubtitle: SidecarSubtitle? = null,
    /** There's an episode after (before) this one that may be played: next (previous) chapter plays it. */
    val hasNextEpisode: Boolean = false,
    val hasPreviousEpisode: Boolean = false,
    /** Going back is allowed: off for a timed account that's low on time (the rewind and previous buttons go). */
    val rewindAllowed: Boolean = true,
    /** Rewinding or fast forwarding, like a tape (shown as "▶▶ 3×"); null when playing normally. */
    val scan: TapeScan? = null,
    /** The video player (the presenter's [PlaybackController] makes and closes it): the screen draws it and drives its controls. */
    val player: Player,
    /** It played to the end: the screen goes black with the controls up, then leaves (see [PlayerEvent.Ended]). */
    val ended: Boolean = false,
    /** Said for a few seconds: a report saved ("Thanks: reported"), a pick that didn't work. */
    val notice: String? = null,
    val controls: ControlsShown = ControlsShown.HIDDEN,
)

/** A subtitle file the player loads next to the video. [id] tells its track apart from those in the file. */
data class SidecarSubtitle(
    val id: String,
    val url: String,
    val mimeType: String,
    val language: String?,
    val label: String?,
) {
    companion object {
        /** What every [id] starts with (Media3 may put its own source number before it). */
        const val ID_PREFIX = "sidecar-"
    }
}

/** One way to stream it, as the picker shows it: [label] "Direct play", [detail] "MKV, as it is". */
data class StreamOption(val label: String, val detail: String, val selected: Boolean)

sealed interface PlayerEvent : UiEvent {
    /** The stream picker's choice: the index in [NowPlaying.streamOptions]. */
    data class StreamSelected(val index: Int) : PlayerEvent

    /** A version, audio track or subtitles picked, by [id] (null: subtitles off). */
    data class OptionPicked(val setting: PlaybackSetting, val id: String?) : PlayerEvent

    /** Plays the episode after this one. */
    data object NextEpisode : PlayerEvent

    /** Plays the episode before this one. */
    data object PreviousEpisode : PlayerEvent

    /** LEFT or RIGHT with the buttons hidden: a skip back or [forward]. */
    data class Skip(val forward: Boolean) : PlayerEvent

    /** A movie's previous chapter button. */
    data object PreviousChapter : PlayerEvent

    /** Play pressed after the end: from the start again. */
    data object PlayAgain : PlayerEvent

    /** Rewind or fast forward pressed: the next speed that way (see [TapeScan.after]). */
    data class TapePressed(val direction: TapeDirection) : PlayerEvent

    /** Play pressed while the tape runs fast. */
    data object PlayNormally : PlayerEvent

    /** The video player paused, or started playing again. */
    data class PausedChanged(val paused: Boolean) : PlayerEvent

    /** It played to the end. */
    data object Ended : PlayerEvent

    /** It's loading or playing (after the end: sought back, or played again). */
    data object Replaying : PlayerEvent

    /** The stream failed with Media3's [errorCode], and there's no other way to play it. */
    data class PlaybackFailed(val errorCode: Int) : PlayerEvent

    /** OK on "Retry" after [PlaybackFailed]. */
    data object Retry : PlayerEvent

    /** A key asked for [controls], or was pressed with them up: they stay a while longer. */
    data class ShowControls(val controls: ControlsShown) : PlayerEvent

    data object HideControls : PlayerEvent

    /** The playback panel opened ([open]) or closed. */
    data class OptionsShown(val open: Boolean) : PlayerEvent

    /** "Report a bad ending", seen at [positionMs]. */
    data class ReportBadEnding(val positionMs: Long) : PlayerEvent
}
