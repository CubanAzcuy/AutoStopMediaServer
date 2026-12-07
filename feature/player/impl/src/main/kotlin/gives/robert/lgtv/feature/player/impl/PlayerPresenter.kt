package gives.robert.lgtv.feature.player.impl

import android.app.Application
import gives.robert.lgtv.data.email.api.EndingReportEmails
import gives.robert.lgtv.data.library.api.EndingReports
import kotlinx.coroutines.awaitCancellation
import java.util.UUID
import gives.robert.lgtv.data.library.api.LibraryRepository
import gives.robert.lgtv.feature.moviedetails.api.MovieDetails
import gives.robert.lgtv.feature.moviedetails.api.TitleOverview
import gives.robert.lgtv.sdk.session.isGrid
import gives.robert.lgtv.sdk.session.isSimpleApp
import kotlinx.coroutines.delay
import kotlin.time.Duration.Companion.seconds
import gives.robert.lgtv.data.library.api.Picks
import gives.robert.lgtv.data.library.api.choiceOf
import gives.robert.lgtv.data.library.api.defaultAudio
import gives.robert.lgtv.data.library.api.defaultSubtitle
import gives.robert.lgtv.data.library.api.picksFor
import android.util.Log
import dev.zacsweers.metro.ClassKey
import dev.zacsweers.metro.ContributesIntoMap
import dev.zacsweers.metro.Inject
import dev.zacsweers.metro.binding
import gives.robert.lgtv.feature.player.api.Player
import gives.robert.lgtv.presenter.Presenter
import gives.robert.lgtv.presenter.PresenterScope
import gives.robert.lgtv.presenter.StatefulPresenter
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.library.ItemType
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.api.library.PlayMethod
import gives.robert.lgtv.sdk.api.library.PlaybackEvent
import gives.robert.lgtv.sdk.api.library.PlaybackReport
import gives.robert.lgtv.sdk.api.library.PlaybackStream
import gives.robert.lgtv.sdk.api.library.StreamFormat
import gives.robert.lgtv.sdk.session.AccountSession
import gives.robert.lgtv.sdk.session.SessionScope
import gives.robert.lgtv.ui.boardAccent
import gives.robert.lgtv.ui.format.clock
import gives.robert.lgtv.ui.loading.Destination
import gives.robert.lgtv.ui.loading.LoadingPhrases
import gives.robert.lgtv.ui.message
import gives.robert.lgtv.ui.playback.PlaybackSetting
import gives.robert.lgtv.ui.playback.playbackChoicesOf
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.launch
import okhttp3.OkHttpClient
import kotlin.time.Duration.Companion.milliseconds

/**
 * The player: loads the item (title, versions and their tracks) and the ways the server can
 * stream the picked version. Keeps the picks (version, audio, subtitles, which stream); changing
 * one asks the server again. Playback itself (play, pause, seek, the clock, picking the tracks
 * inside a directly played file) is the screen's video player.
 */
@ContributesIntoMap(SessionScope::class, binding = binding<Presenter<*, *>>())
@ClassKey(PlayerPresenter::class)
@Inject
class PlayerPresenter(
    /** Who's signed in, where. */
    private val active: AccountSession,
    /** The account's picks per title, kept when they change here. */
    private val library: LibraryRepository,
    private val phrases: LoadingPhrases,
    /** The app's shared HTTP client: the video streams over it too. */
    private val okHttp: OkHttpClient,
    /** For the video player and its media session. */
    private val application: Application,
    /** "Report a bad ending": saved on the TV, */
    private val endingReports: EndingReports,
    /** then emailed. */
    private val endingReportEmails: EndingReportEmails,
) :
    StatefulPresenter<PlayerEvent, PlayerState, PlayerPresenter.Internal>(Internal()) {

    companion object {
        private const val TAG = "PlayerPresenter"

        /** Black, with the controls up, this long after the end before leaving. */
        private val AFTER_END = 3.seconds

        /** How often rewinding moves the picture back. */
        private const val REWIND_TICK_MS = 300L
    }

    /**
     * [key]: what to play (item, start), from the route. [versionId] / [audioId] / [subtitleId]:
     * the picks, starting from the route's and changed in the player's settings (null subtitle = off).
     */
    data class Internal(
        val key: Player? = null,
        val loading: Boolean = true,
        val error: String? = null,
        val item: MediaItem? = null,
        val versionId: String? = null,
        val audioId: String? = null,
        val subtitleId: String? = null,
        /** The ways to play it, best first (see LibraryRepository.possibleStreams). */
        val streams: List<PlaybackStream> = emptyList(),
        /** Which of [streams] plays: the best, unless the picker chose another. */
        val selected: Int = 0,
        /** The episode after this one (an episode), for next chapter; null for a movie or the last. */
        val nextEpisode: MediaItem? = null,
        /** The episode before this one, for previous chapter; null for a movie or the first. */
        val previousEpisode: MediaItem? = null,
        /** Rewinding or fast forwarding, like a tape; null when playing normally. */
        val scan: TapeScan? = null,
        /** It played to the end (leaving in [AFTER_END], once the playback panel is closed). */
        val ended: Boolean = false,
        /** The playback panel is open: nothing leaves while it is. */
        val optionsOpen: Boolean = false,
        /** Said after a report ("Thanks: reported"). */
        val notice: String? = null,
        /** The video player this screen holds now (see [holdPlayer]); a new one each time the screen starts. */
        val playerId: String? = null,
    )

    /** The video player, while the screen is showing (see [holdPlayer]). */
    private var video: VideoPlayer? = null

    // Callbacks the state carries, made once.
    private val onStreamSelected: (Int) -> Unit = { sink(PlayerEvent.StreamSelected(it)) }
    private val onVersion: (String?) -> Unit = { id -> id?.let { sink(PlayerEvent.VersionSelected(it)) } }
    private val onAudio: (String?) -> Unit = { id -> id?.let { sink(PlayerEvent.AudioSelected(it)) } }
    private val onSubtitle: (String?) -> Unit = { sink(PlayerEvent.SubtitleSelected(it)) }
    private val onNextEpisode: () -> Unit = { sink(PlayerEvent.NextEpisode) }
    private val onPreviousEpisode: () -> Unit = { sink(PlayerEvent.PreviousEpisode) }
    private val onRewind: () -> Unit = { sink(PlayerEvent.TapePressed(TapeDirection.REWIND)) }
    private val onFastForward: () -> Unit = { sink(PlayerEvent.TapePressed(TapeDirection.FAST_FORWARD)) }
    private val onPlayNormally: () -> Unit = { sink(PlayerEvent.PlayNormally) }
    private val onPlayback: (PlaybackEvent, Long, Boolean) -> Unit = { event, at, paused -> sink(PlayerEvent.Progress(event, at, paused)) }
    private val onEnded: () -> Unit = { sink(PlayerEvent.Ended) }
    private val onOptionsShown: (Boolean) -> Unit = { open -> sink(PlayerEvent.OptionsShown(open)) }
    private val onReportBadEnding: (Long) -> Unit = { positionMs -> sink(PlayerEvent.ReportBadEnding(positionMs)) }


    private enum class Work { Load, Streams, NextEpisode, PreviousEpisode, Leave, Player, Rewind }

    override suspend fun PresenterScope<Internal>.onStart() {
        launch(Work.Player) { holdPlayer() }
        launchOnce(Work.Load) { load(key<Player>()) }
        // The picked stream plays (another pick switches, keeping the place).
        whileSet({ state -> state.playerId?.let { state.streams.getOrNull(state.selected) } }) { stream -> playStream(stream) }
    }

    /**
     * Makes the video player (with its media session) and keeps it while the screen shows;
     * released when the screen goes. Released after the screen's last report (that runs as the
     * screen leaves; this ends after it), so the stop report still reads the position.
     */
    private suspend fun PresenterScope<Internal>.holdPlayer() {
        val made = VideoPlayer(application, okHttp)
        video = made
        try {
            updateInternal { copy(playerId = UUID.randomUUID().toString()) }
            awaitCancellation()
        } finally {
            made.release()
            if (video === made) video = null
        }
    }

    /** Plays [stream] with what Now playing shows: the title and its picture. */
    private fun PresenterScope<Internal>.playStream(stream: PlaybackStream) {
        val item = internalState.item ?: return
        val key = internalState.key ?: return
        video?.play(stream, key.startMs, item.name, item.artwork.tall)
    }

    /**
     * The item (for its title and tracks) and where to stream it from, together. Opened without
     * picks (from Home, the next episode…), the account's last ones for the title are used, once
     * its tracks are known.
     */
    private suspend fun PresenterScope<Internal>.load(key: Player) = coroutineScope {
        val saved = if (key.versionId == null) library.choice(key.itemId) else null
        val details = async { library.details(key.itemId) }
        val keyPicks = Picks(key.versionId, key.audioId, key.subtitleId)
        val streams = if (saved != null) null else async { library.possibleStreams(key.itemId, key.versionId, key.audioId, key.subtitleId) }
        val result = details.await()
        val picks = if (saved != null && result is ApiResult.Content) saved.picksFor(result.value.versions) else keyPicks
        val source = streams?.await() ?: library.possibleStreams(key.itemId, picks.versionId, picks.audioId, picks.subtitleId)
        updateInternal {
            when (result) {
                is ApiResult.Content -> copy(
                    key = key,
                    loading = false,
                    item = result.value,
                    versionId = picks.versionId,
                    audioId = picks.audioId,
                    subtitleId = picks.subtitleId,
                ).withStreams(source)
                is ApiResult.Error -> copy(key = key, loading = false, error = result.type.message)
            }
        }
        val item = (result as? ApiResult.Content)?.value
        if (item?.type == ItemType.EPISODE) {
            launch(Work.NextEpisode) { loadNextEpisode(item.id) }
            item.seriesId?.let { seriesId -> launch(Work.PreviousEpisode) { loadPreviousEpisode(seriesId, item.id) } }
        }
    }

    /** The episode after [episodeId], so next chapter can go to it. */
    private suspend fun PresenterScope<Internal>.loadNextEpisode(episodeId: String) {
        when (val result = library.nextEpisode(episodeId)) {
            is ApiResult.Content -> updateInternal { copy(nextEpisode = result.value) }
            is ApiResult.Error -> Log.w(TAG, "next episode failed: ${result.type}")
        }
    }

    /** The episode before [episodeId] in its show ([seriesId]), so previous chapter can go to it. */
    private suspend fun PresenterScope<Internal>.loadPreviousEpisode(seriesId: String, episodeId: String) {
        when (val result = library.episodes(seriesId)) {
            is ApiResult.Content -> {
                val episodes = result.value
                val index = episodes.indexOfFirst { it.id == episodeId }
                if (index > 0) updateInternal { copy(previousEpisode = episodes[index - 1]) }
            }
            is ApiResult.Error -> Log.w(TAG, "episodes failed: ${result.type}")
        }
    }

    /** Swaps this player for [next]'s (BACK still goes to where the first one started). */
    private fun PresenterScope<Internal>.playEpisode(next: MediaItem?) {
        next ?: return
        navigator.back()
        val fromDetails = internalState.key?.fromDetails ?: false
        navigator.push(Player(next.id, versionId = null, audioId = null, subtitleId = null, startMs = next.userData.resumePosition?.inWholeMilliseconds ?: 0, fromDetails = fromDetails))
    }

    /** After [AFTER_END] (the panel closed): leave, unless the panel's open (closing it starts this again). */
    private fun PresenterScope<Internal>.leaveSoon() {
        launch(Work.Leave) {
            delay(AFTER_END)
            if (!internalState.optionsOpen) leave()
        }
    }

    /**
     * Played to the end: the grid look goes back (to the grid, which swaps what was watched);
     * otherwise to the title's page: back to it when it opened the player, else it in the
     * player's place (a show's page for an episode in the full app).
     */
    private fun PresenterScope<Internal>.leave() {
        val now = internalState
        val key = now.key ?: return navigator.back()
        val item = now.item
        navigator.back()
        if (active.isGrid || key.fromDetails || item == null) return
        navigator.push(
            when {
                active.isSimpleApp -> TitleOverview(item.id)
                item.type == ItemType.EPISODE && item.seriesId != null -> MovieDetails(item.seriesId!!)
                else -> MovieDetails(item.id)
            },
        )
    }

    override suspend fun PresenterScope<Internal>.onEvent(event: PlayerEvent) {
        when (event) {
            // Another way to stream the same picks: the screen's player switches, keeping its place.
            is PlayerEvent.StreamSelected -> updateInternal { copy(selected = event.index.coerceIn(streams.indices)) }
            is PlayerEvent.VersionSelected -> {
                pick { item ->
                    // Another file: its own tracks, so back to its defaults.
                    val version = item.versions.firstOrNull { it.id == event.versionId } ?: return@pick this
                    copy(versionId = version.id, audioId = version.defaultAudio()?.id, subtitleId = version.defaultSubtitle()?.id)
                }
                rememberPicks()
            }
            is PlayerEvent.AudioSelected -> {
                pick { copy(audioId = event.trackId) }
                rememberPicks()
            }
            is PlayerEvent.SubtitleSelected -> {
                pick { copy(subtitleId = event.trackId) }
                rememberPicks()
            }
            is PlayerEvent.Progress -> report(event)
            PlayerEvent.NextEpisode -> playEpisode(internalState.nextEpisode)
            PlayerEvent.PreviousEpisode -> playEpisode(internalState.previousEpisode)
            is PlayerEvent.TapePressed -> runTape(TapeScan.after(internalState.scan, event.direction))
            PlayerEvent.PlayNormally -> runTape(null)
            PlayerEvent.Ended -> if (!internalState.ended) {
                // A tape stops at its end.
                runTape(null)
                updateInternal { copy(ended = true) }
                leaveSoon()
            }
            is PlayerEvent.OptionsShown -> {
                updateInternal { copy(optionsOpen = event.open) }
                if (!event.open && internalState.ended) leaveSoon()
            }
            is PlayerEvent.ReportBadEnding -> internalState.item?.let { item ->
                endingReports.report(item, event.positionMs)
                updateInternal { copy(notice = "Thanks: the ending of ${item.name} is reported") }
                endingReportEmails.sendUnsent()
            }
        }
    }

    /**
     * Runs the tape as [scan] says: fast forward plays faster; rewind (a player can't play
     * backwards) pauses and steps the picture back every [REWIND_TICK_MS]; null plays normally.
     * Rewinding to the start stops there, paused, like a tape.
     */
    private suspend fun PresenterScope<Internal>.runTape(scan: TapeScan?) {
        val tape = video ?: return
        cancel(Work.Rewind)
        updateInternal { copy(scan = scan) }
        tape.onPlayWhileScanning = if (scan == null) null else onPlayNormally
        when (scan?.direction) {
            null -> tape.playNormally()
            TapeDirection.FAST_FORWARD -> tape.fastForward(scan.speed)
            TapeDirection.REWIND -> {
                tape.startRewind()
                launch(Work.Rewind) {
                    // Its own count: each seek lands on the nearest whole picture, not exactly here.
                    var rewoundTo = tape.positionMs
                    while (rewoundTo > 0) {
                        delay(REWIND_TICK_MS)
                        rewoundTo -= (REWIND_TICK_MS * scan.speed).toLong()
                        tape.rewindTo(rewoundTo)
                    }
                    updateInternal { copy(scan = null) }
                    tape.onPlayWhileScanning = null
                    tape.playNormally(paused = true)
                    tape.rewindTo(0)
                }
            }
        }
    }

    /** Sends [progress] to the server, with what's playing (fire and forget: a lost one is replaced in seconds). */
    private fun PresenterScope<Internal>.report(progress: PlayerEvent.Progress) {
        val now = internalState
        val item = now.item ?: return
        val stream = now.streams.getOrNull(now.selected) ?: return
        val report = PlaybackReport(
            itemId = item.id,
            event = progress.event,
            position = progress.positionMs.milliseconds,
            duration = item.runtime,
            paused = progress.paused,
            stream = stream,
            versionId = now.versionId ?: item.versions.firstOrNull()?.id,
            audioId = now.audioId,
            subtitleId = now.subtitleId,
        )
        library.reportPlayback(report)
    }

    /**
     * Changes the picks with [change], then asks the server again how to stream them (a transcode
     * bakes in the audio and subtitles; another version is another file).
     */
    private suspend fun PresenterScope<Internal>.pick(change: Internal.(MediaItem) -> Internal) {
        val item = internalState.item ?: return
        updateInternal { change(item) }
        launch(Work.Streams) {
            val now = internalState
            val playing = now.streams.getOrNull(now.selected)
            val source = library.possibleStreams(item.id, now.versionId, now.audioId, now.subtitleId)
            updateInternal { withStreams(source, keep = playing) }
        }
    }

    /** Keeps this account's picks for the title, for next time (on its details page and here). */
    private suspend fun PresenterScope<Internal>.rememberPicks() {
        val now = internalState
        val item = now.item ?: return
        library.saveChoice(item.id, choiceOf(item.versions, now.versionId, now.audioId, now.subtitleId))
    }

    /**
     * The server's answer as the streams to play, best first; or why there are none. The first
     * plays, unless one is the same kind as [keep] (what was playing before a pick: picking
     * another audio track on the server's stream stays on the server's stream).
     */
    private fun Internal.withStreams(source: ApiResult<List<PlaybackStream>>, keep: PlaybackStream? = null): Internal {
        if (source is ApiResult.Error) Log.w(TAG, "no streams: ${source.type}")
        // What the server offered, best first (no URLs: they're long and say where the server is).
        (source as? ApiResult.Content)?.value?.let { offered ->
            Log.i(TAG, "streams: " + offered.joinToString { "${it.method} ${it.format} ${it.container}" })
        }
        val offered = (source as? ApiResult.Content)?.value.orEmpty()
        return copy(
            streams = offered,
            selected = keep?.let { previous -> offered.indexOfFirst { it.method == previous.method && it.format == previous.format } }
                ?.takeIf { it >= 0 } ?: 0,
            error = when (source) {
                is ApiResult.Error -> source.type.message
                is ApiResult.Content -> "The server has no way to play this here".takeIf { source.value.isEmpty() }
            },
        )
    }

    override fun Internal.toUiState() = PlayerState(
        loadingMessage = phrases.message(Destination.Playback, active.kind.boardAccent()).takeIf { loading },
        error = error,
        // Ready once there's something to play: the item, and at least one stream.
        nowPlaying = video?.player?.let { player ->
            if (item != null && key != null && streams.isNotEmpty()) nowPlayingOf(item, key, streams[selected.coerceIn(streams.indices)], player) else null
        },
    )

    /** The title, the picks as the details page's chips word them, the settings, and where the tracks are. */
    private fun Internal.nowPlayingOf(item: MediaItem, key: Player, stream: PlaybackStream, player: androidx.media3.common.Player): NowPlaying {
        val choices = playbackChoicesOf(item.versions, versionId, audioId, subtitleId, onVersion, onAudio, onSubtitle)
        val subtitles = choices[PlaybackSetting.Subtitles]?.selected?.short
        val picks = listOfNotNull(
            choices[PlaybackSetting.Version]?.selected?.short,
            choices[PlaybackSetting.Audio]?.selected?.short,
            subtitles?.let { if (subtitleId == null) "Subtitles off" else it },
        )
        val version = item.versions.firstOrNull { it.id == versionId } ?: item.versions.firstOrNull()
        // Inside the file, the tracks are in the server's order: the picked one's place among them
        // is its place in the player's list (subtitles in separate files aren't in the file).
        val audioPosition = version?.audio?.indexOfFirst { it.id == audioId }?.takeIf { it >= 0 }
        val embeddedSubtitles = version?.subtitles.orEmpty().filter { !it.isExternal }
        val subtitlePosition = embeddedSubtitles.indexOfFirst { it.id == subtitleId }.takeIf { it >= 0 }

        return NowPlaying(
            title = item.name,
            picks = picks.joinToString(" · "),
            duration = item.runtime?.clock(),
            stream = stream,
            startMs = key.startMs,
            uri = stream.url,
            fallbacks = streams.filter { it != stream },
            durationMs = item.runtime?.inWholeMilliseconds,
            chapterStartsMs = item.chapters.map { it.start.inWholeMilliseconds }.sorted(),
            streamOptions = streams.map { StreamOption(it.label(), it.detail(), selected = it == stream) },
            onStreamSelected = onStreamSelected,
            onPlayback = onPlayback,
            player = player,
            onNextEpisode = onNextEpisode.takeIf { nextEpisode != null },
            onPreviousEpisode = onPreviousEpisode.takeIf { previousEpisode != null },
            scan = scan,
            onRewind = onRewind,
            onFastForward = onFastForward,
            onPlayNormally = onPlayNormally,
            settings = choices,
            audioPosition = audioPosition,
            subtitlePosition = subtitlePosition,
            subtitlesOff = subtitleId == null,
            ended = ended,
            onEnded = onEnded,
            onOptionsShown = onOptionsShown,
            onReportBadEnding = onReportBadEnding,
            notice = notice,
        )
    }
}

/** "Direct play", "Remux (server)", "Transcode (server)". */
private fun PlaybackStream.label(): String = when (method) {
    PlayMethod.DIRECT_PLAY -> "Direct play"
    PlayMethod.DIRECT_STREAM -> "Remux (server)"
    PlayMethod.TRANSCODE -> "Transcode (server)"
}

/** "MKV, as it is" / "HLS · TS segments". */
private fun PlaybackStream.detail(): String {
    val container = container?.uppercase()
    return when (format) {
        StreamFormat.FILE -> listOfNotNull(container, "as it is").joinToString(", ")
        StreamFormat.HLS -> listOfNotNull("HLS", container?.let { "$it segments" }).joinToString(" · ")
    }
}
