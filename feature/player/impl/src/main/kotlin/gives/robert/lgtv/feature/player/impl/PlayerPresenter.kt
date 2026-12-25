package gives.robert.lgtv.feature.player.impl

import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.media3.common.Player as MediaPlayer
import androidx.navigation3.runtime.NavKey
import dev.zacsweers.metro.ClassKey
import dev.zacsweers.metro.ContributesIntoMap
import dev.zacsweers.metro.Inject
import dev.zacsweers.metro.binding
import gives.robert.lgtv.data.email.api.EndingReportEmails
import gives.robert.lgtv.data.library.api.EndingReports
import gives.robert.lgtv.data.library.api.LibraryRepository
import gives.robert.lgtv.data.library.api.Picks
import gives.robert.lgtv.feature.main.api.rememberTrackPicks
import gives.robert.lgtv.feature.moviedetails.api.MovieDetails
import gives.robert.lgtv.feature.moviedetails.api.TitleOverview
import gives.robert.lgtv.feature.player.api.Player
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.Presenter
import gives.robert.lgtv.presenter.Screen
import gives.robert.lgtv.presenter.StartedEffect
import gives.robert.lgtv.presenter.StartedOnceEffect
import gives.robert.lgtv.presenter.WhileSetEffect
import gives.robert.lgtv.presenter.rememberEventSink
import gives.robert.lgtv.presenter.rememberRetained
import gives.robert.lgtv.presenter.rememberRetainedScope
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.contentOrNull
import gives.robert.lgtv.sdk.api.library.ItemType
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.api.library.PlayMethod
import gives.robert.lgtv.sdk.api.library.PlaybackReport
import gives.robert.lgtv.sdk.api.library.PlaybackStream
import gives.robert.lgtv.sdk.api.library.StreamFormat
import gives.robert.lgtv.sdk.session.AccountSession
import gives.robert.lgtv.sdk.session.SessionScope
import gives.robert.lgtv.sdk.session.isGrid
import gives.robert.lgtv.sdk.session.isSimpleApp
import gives.robert.lgtv.ui.boardAccent
import gives.robert.lgtv.ui.format.clock
import gives.robert.lgtv.ui.loading.Destination
import gives.robert.lgtv.ui.loading.LoadingPhrases
import gives.robert.lgtv.ui.message
import gives.robert.lgtv.ui.playback.PlaybackSetting
import gives.robert.lgtv.ui.playback.playbackChoicesOf
import gives.robert.lgtv.ui.rememberLoadingMessage
import kotlin.time.Duration.Companion.milliseconds
import kotlin.time.Duration.Companion.seconds
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.awaitCancellation
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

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
    /** The account's picks per title, and where playback is. */
    private val library: LibraryRepository,
    private val loadPlayback: LoadPlayback,
    private val phrases: LoadingPhrases,
    private val controllers: PlaybackController.Factory,
    /** "Report a bad ending": saved on the TV, */
    private val endingReports: EndingReports,
    /** then emailed. */
    private val endingReportEmails: EndingReportEmails,
) : Presenter<PlayerEvent, PlayerState> {

    companion object {
        /** Black, with the controls up, this long after the end before leaving. */
        private val AFTER_END = 3.seconds
    }

    /** The ways to play the picks, best first, and which one plays: the best, unless another was chosen. */
    private data class Streams(val offered: List<PlaybackStream> = emptyList(), val selected: Int = 0) {
        val playing: PlaybackStream? get() = offered.getOrNull(selected)
    }

    /** What the server answered: the title, why it can't play, the ways to play it and the episodes around it. */
    private data class Kept(
        val item: MediaItem? = null,
        val error: String? = null,
        val streams: Streams = Streams(),
        val neighbours: Neighbours = Neighbours(),
    )

    @Composable
    override fun present(key: NavKey?, navigator: Navigator): Screen<PlayerState, PlayerEvent> {
        val opened = key as Player
        var kept by rememberRetained { mutableStateOf(Kept()) }
        // Changed picks being asked about: a transcode bakes in the audio and subtitles, another version is another file.
        var asking by rememberRetained { mutableStateOf<Picks?>(null) }
        // Played to the end: leaves in AFTER_END, unless the playback panel is open.
        var ended by rememberRetained { mutableStateOf(false) }
        var optionsOpen by rememberRetained { mutableStateOf(false) }
        var notice by rememberRetained { mutableStateOf<String?>(null) }
        // Where a new video player starts: where the route says, then where the last one was.
        var startMs by rememberRetained { mutableLongStateOf(opened.startMs) }
        var controller by remember { mutableStateOf<PlaybackController?>(null) }
        val scan = controller?.scan?.collectAsState()?.value
        val tracks = rememberTrackPicks(library)
        val scope = rememberRetainedScope()

        StartedOnceEffect {
            when (val loaded = loadPlayback(opened)) {
                is ApiResult.Error -> kept = kept.copy(error = loaded.type.message)
                is ApiResult.Content -> {
                    tracks.start(loaded.value.picks)
                    kept = kept.copy(
                        item = loaded.value.item,
                        error = problemOf(loaded.value.streams),
                        streams = streamsOf(loaded.value.streams),
                    )
                    val neighbours = loadPlayback.neighbours(loaded.value.item)
                    kept = kept.copy(neighbours = neighbours)
                }
            }
        }
        // The video player holds a decoder: made while the screen shows, closed when it goes (after
        // the screen's last report, which reads its position).
        StartedEffect {
            val made = controllers.create()
            controller = made
            try {
                awaitCancellation()
            } finally {
                if (kept.streams.playing != null) startMs = made.player.currentPosition
                controller = null
                made.close()
            }
        }
        // The picked stream plays (another one switches, keeping the place).
        SideEffect(controller, kept.streams.playing, kept.item) {
            val playing = kept.streams.playing
            val title = kept.item
            if (playing != null && title != null) controller?.play(playing, startMs, title.name, title.artwork.tall)
        }
        WhileSetEffect(asking) { picks ->
            kept.item?.let { title ->
                val answer = loadPlayback.streams(title.id, picks)
                kept = kept.copy(streams = streamsOf(answer, keep = kept.streams.playing), error = problemOf(answer))
            }
            asking = null
        }

        StartedEffect(ended, optionsOpen) {
            if (ended && !optionsOpen) {
                delay(AFTER_END)
                navigator.back()
                kept.item?.let { title -> pageAfter(title, opened) }?.let { page -> navigator.push(page) }
            }
        }

        val eventSink = rememberEventSink<PlayerEvent> { event ->
            when (event) {
                is PlayerEvent.StreamSelected -> if (event.index in kept.streams.offered.indices) kept = kept.copy(streams = kept.streams.copy(selected = event.index))
                is PlayerEvent.OptionPicked -> kept.item?.let { title ->
                    tracks.pick(title, event.setting, event.id)
                    asking = tracks.picks
                }
                // Tells the server where playback is (sent in the background, even as the screen goes).
                is PlayerEvent.Progress -> kept.item?.let { title ->
                    kept.streams.playing?.let { playing -> library.reportPlayback(reportOf(title, playing, tracks.picks, event)) }
                }
                // Swaps this player for the episode's (BACK still goes to where the first one started).
                PlayerEvent.NextEpisode, PlayerEvent.PreviousEpisode ->
                    (if (event == PlayerEvent.NextEpisode) kept.neighbours.next else kept.neighbours.previous)?.let { episode ->
                        navigator.back()
                        navigator.push(playerFor(episode, opened))
                    }
                is PlayerEvent.TapePressed -> controller?.tapePressed(event.direction)
                PlayerEvent.PlayNormally -> controller?.playNormally()
                PlayerEvent.Ended -> if (!ended) {
                    // A tape stops at its end.
                    controller?.playNormally()
                    ended = true
                }
                is PlayerEvent.OptionsShown -> optionsOpen = event.open
                is PlayerEvent.ReportBadEnding -> kept.item?.let { title ->
                    scope.launch {
                        // Started, it's saved even if the screen goes; the email follows in the background.
                        withContext(NonCancellable) {
                            endingReports.report(title, event.positionMs)
                            endingReportEmails.sendUnsent()
                        }
                        notice = "Thanks: the ending of ${title.name} is reported"
                    }
                }
            }
        }

        val (shown, error, streams, neighbours) = kept
        val playing = streams.playing
        val player = controller?.player
        return Screen(
            PlayerState(
                loadingMessage = rememberLoadingMessage(phrases, Destination.Playback, active.kind.boardAccent(), loading = shown == null && error == null),
                error = error,
                // Ready once there's something to play: the item, and at least one stream.
                nowPlaying = if (shown == null || playing == null || player == null) null
                else remember(shown, streams, tracks.picks, player, startMs) { nowPlayingOf(shown, streams, playing, tracks.picks, player, startMs) }.copy(
                    hasNextEpisode = neighbours.next != null,
                    hasPreviousEpisode = neighbours.previous != null,
                    scan = scan,
                    ended = ended,
                    notice = notice,
                ),
            ),
            eventSink,
        )
    }

    /**
     * The page that takes the player's place once [title] played to the end. Null when going back is
     * enough: to the grid (which swaps what was watched), or to the title's page that opened the
     * player. A show's page for an episode in the full app.
     */
    private fun pageAfter(title: MediaItem, opened: Player): NavKey? {
        val seriesId = title.seriesId
        return when {
            active.isGrid || opened.fromDetails -> null
            active.isSimpleApp -> TitleOverview(title.id)
            title.type == ItemType.EPISODE && seriesId != null -> MovieDetails(seriesId)
            else -> MovieDetails(title.id)
        }
    }

    private fun playerFor(episode: MediaItem, opened: Player) = Player(
        episode.id,
        versionId = null,
        audioId = null,
        subtitleId = null,
        startMs = episode.userData.resumePosition?.inWholeMilliseconds ?: 0,
        fromDetails = opened.fromDetails,
    )

    private fun reportOf(title: MediaItem, playing: PlaybackStream, picks: Picks, progress: PlayerEvent.Progress) = PlaybackReport(
        itemId = title.id,
        event = progress.event,
        position = progress.positionMs.milliseconds,
        duration = title.runtime,
        paused = progress.paused,
        stream = playing,
        versionId = picks.versionId ?: title.versions.firstOrNull()?.id,
        audioId = picks.audioId,
        subtitleId = picks.subtitleId,
    )

    /** The server's answer: the first plays, unless one is the same kind as [keep] (what was playing before a pick). */
    private fun streamsOf(answer: ApiResult<List<PlaybackStream>>, keep: PlaybackStream? = null): Streams {
        val offered = answer.contentOrNull().orEmpty()
        val same = offered.indexOfFirst { it.method == keep?.method && it.format == keep.format }
        return Streams(offered, selected = same.coerceAtLeast(0))
    }

    /** Why nothing can play, or null. */
    private fun problemOf(answer: ApiResult<List<PlaybackStream>>): String? = when (answer) {
        is ApiResult.Error -> answer.type.message
        is ApiResult.Content -> "The server has no way to play this here".takeIf { answer.value.isEmpty() }
    }

    /** The title, the picks as the details page's chips word them, the settings, and where the tracks are. */
    private fun nowPlayingOf(item: MediaItem, streams: Streams, playing: PlaybackStream, picks: Picks, player: MediaPlayer, startMs: Long): NowPlaying {
        val choices = playbackChoicesOf(item.versions, picks.versionId, picks.audioId, picks.subtitleId)
        val chips = listOfNotNull(
            choices[PlaybackSetting.Version]?.selected?.short,
            choices[PlaybackSetting.Audio]?.selected?.short,
            choices[PlaybackSetting.Subtitles]?.selected?.short?.let { if (picks.subtitleId == null) "Subtitles off" else it },
        )
        val version = item.versions.firstOrNull { it.id == picks.versionId } ?: item.versions.firstOrNull()
        // Inside the file, the tracks are in the server's order: the picked one's place among them
        // is its place in the player's list (subtitles in separate files aren't in the file).
        val audioPosition = version?.audio?.indexOfFirst { it.id == picks.audioId }?.takeIf { it >= 0 }
        val embeddedSubtitles = version?.subtitles.orEmpty().filter { !it.isExternal }

        return NowPlaying(
            title = item.name,
            picks = chips.joinToString(" · "),
            duration = item.runtime?.clock(),
            stream = playing,
            startMs = startMs,
            uri = playing.url,
            fallbacks = streams.offered.filter { it != playing },
            durationMs = item.runtime?.inWholeMilliseconds,
            chapterStartsMs = item.chapters.map { it.start.inWholeMilliseconds }.sorted(),
            streamOptions = streams.offered.map { StreamOption(it.label(), it.detail(), selected = it == playing) },
            player = player,
            settings = choices,
            audioPosition = audioPosition,
            subtitlePosition = embeddedSubtitles.indexOfFirst { it.id == picks.subtitleId }.takeIf { it >= 0 },
            subtitlesOff = picks.subtitleId == null,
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
