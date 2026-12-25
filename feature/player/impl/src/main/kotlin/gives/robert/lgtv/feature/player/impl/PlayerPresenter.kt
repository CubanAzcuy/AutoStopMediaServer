package gives.robert.lgtv.feature.player.impl

import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.media3.common.PlaybackException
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
import gives.robert.lgtv.data.library.api.TimeGrace
import gives.robert.lgtv.data.library.api.WatchClock
import gives.robert.lgtv.data.library.api.WatchSession
import gives.robert.lgtv.data.library.api.choiceOf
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
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.contentOrNull
import gives.robert.lgtv.sdk.api.library.ItemType
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.api.library.MediaVersion
import gives.robert.lgtv.sdk.api.library.PlayMethod
import gives.robert.lgtv.sdk.api.library.PlaybackEvent
import gives.robert.lgtv.sdk.api.library.PlaybackReport
import gives.robert.lgtv.sdk.api.library.PlaybackStream
import gives.robert.lgtv.sdk.api.library.StreamFormat
import gives.robert.lgtv.sdk.api.library.SubtitleTrack
import gives.robert.lgtv.sdk.api.server.ServerKind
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
import kotlin.time.Duration
import kotlin.time.Duration.Companion.milliseconds
import kotlin.time.Duration.Companion.seconds
import kotlinx.coroutines.awaitCancellation
import kotlinx.coroutines.delay

/**
 * The player: loads the item (title, versions and their tracks) and the ways the server can
 * stream the picked version. Keeps the picks (version, audio, subtitles, which stream); changing
 * one asks the server again. Playback itself (play, pause, seek, the clock, picking the tracks
 * inside a directly played file) is the screen's video player.
 *
 * It also tells the server where playback is, for as long as the screen shows (see
 * [PlaybackReporter]), hides the controls, and keeps a timed account from moving on to an
 * episode it has no time for, or from going back once it's low on time ([TimeGrace.canRewind]).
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
    /** A timed account's time: what may still be started. */
    private val clock: WatchClock,
    /** "Report a bad ending": saved on the TV, */
    private val endingReports: EndingReports,
    /** then emailed. */
    private val endingReportEmails: EndingReportEmails,
) : Presenter<PlayerEvent, PlayerState> {

    companion object {
        /** Black, with the controls up, this long after the end before leaving. */
        private val AFTER_END = 3.seconds

        /** The controls hide this long after the last key, while playing. */
        private val CONTROLS_FOR = 5.seconds
        private val NOTICE_FOR = 5.seconds

        /** How often a playing video's position goes to the server. */
        private val REPORT_EVERY = 10.seconds

        /** How often to check whether a new stream is ready, before its first report. */
        private val READY_POLL = 500.milliseconds

        /** Media3's error codes for reading the stream, and for the file and the box not getting on. */
        private val READING_ERRORS = PlaybackException.ERROR_CODE_IO_UNSPECIFIED until 3000
        private val PLAYING_ERRORS = 3000 until 7000
    }

    /**
     * The ways to play [picks], best first, and which one plays: the best, unless another was
     * chosen. [picks] are what these streams (and the tracks in them) play, which is behind what's
     * picked while the server is being asked again.
     */
    private data class Streams(
        val offered: List<PlaybackStream> = emptyList(),
        val selected: Int = 0,
        val picks: Picks = Picks(null, null, null),
    ) {
        val playing: PlaybackStream? get() = offered.getOrNull(selected)
    }

    /** New [picks] being asked about, after [setting] changed; [switched]: the file playing already shows them. */
    private data class Asking(val picks: Picks, val setting: PlaybackSetting, val switched: Boolean)

    /** The controls over the video; each key that wants them counts in [presses], which restarts their hiding. */
    private data class Controls(val shown: ControlsShown = ControlsShown.HIDDEN, val presses: Int = 0)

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
        var asking by rememberRetained { mutableStateOf<Asking?>(null) }
        // Played to the end: leaves in AFTER_END, unless the playback panel is open.
        var ended by rememberRetained { mutableStateOf(false) }
        var optionsOpen by rememberRetained { mutableStateOf(false) }
        var notice by rememberRetained { mutableStateOf<String?>(null) }
        // Playback failed with no other way to play it: why.
        var failure by rememberRetained { mutableStateOf<String?>(null) }
        var controls by rememberRetained { mutableStateOf(Controls()) }
        // Where a new video player starts: where the route says, then where the last one was.
        var startMs by rememberRetained { mutableLongStateOf(opened.startMs) }
        // Paused now; a new video player starts that way, as the last one was left.
        var paused by rememberRetained { mutableStateOf(false) }
        var controller by remember { mutableStateOf<PlaybackController?>(null) }
        val scan = controller?.scan?.collectAsState()?.value
        val session by clock.session.collectAsStateWithLifecycle()
        val rewindAllowed = TimeGrace.canRewind(session)
        val tracks = rememberTrackPicks(library)
        val reporter = rememberRetained { PlaybackReporter(library) }

        StartedOnceEffect {
            when (val loaded = loadPlayback(opened)) {
                is ApiResult.Error -> kept = kept.copy(error = loaded.type.message)
                is ApiResult.Content -> {
                    tracks.start(loaded.value.picks)
                    kept = kept.copy(
                        item = loaded.value.item,
                        error = problemOf(loaded.value.streams),
                        streams = streamsOf(loaded.value.streams, loaded.value.item, loaded.value.picks),
                    )
                    val neighbours = loadPlayback.neighbours(loaded.value.item)
                    kept = kept.copy(neighbours = neighbours)
                }
            }
        }
        // The video player holds a decoder: made while the screen shows, closed when it goes, after
        // the server has been told where it stopped.
        StartedEffect {
            val made = controllers.create()
            controller = made
            try {
                awaitCancellation()
            } finally {
                val position = made.player.currentPosition
                if (kept.streams.playing != null) {
                    startMs = position
                    // Rewinding pauses the player, but that isn't the viewer pausing.
                    paused = made.scan.value == null && !made.player.playWhenReady
                }
                reporter.stop(position.milliseconds)
                clock.stopped()
                failure = null
                controller = null
                made.close()
            }
        }
        // The picked stream plays (another one switches, keeping the place).
        // A subtitle file picked for a directly played stream is loaded with it.
        val sidecar = sidecarOf(kept.item, kept.streams)
        SideEffect(controller, kept.streams.playing, kept.item, sidecar) {
            val made = controller
            val playing = kept.streams.playing
            val title = kept.item
            if (made != null && playing != null && title != null) {
                reporter.switchingTo(playing, made.player.currentPosition.milliseconds)
                made.play(playing, startMs, title.name, title.artwork.tall, startPaused = paused, subtitle = sidecarOf(title, kept.streams))
            }
        }
        // The remote's media keys, the TV and voice drive the video player directly: it has to know too.
        SideEffect(controller, rewindAllowed) { controller?.rewindAllowed = rewindAllowed }
        StartedEffect(controller) {
            controller?.rewindRefused?.collect {
                notice = rewindOffText(clock.session.value)
                controls = shownForNotice(controls)
            }
        }
        // A tape still rewinding when the time gets low stops, and it plays on.
        SideEffect(rewindAllowed, scan) {
            if (!rewindAllowed && scan?.direction == TapeDirection.REWIND) {
                controller?.playNormally()
                notice = rewindOffText(session)
                controls = shownForNotice(controls)
            }
        }
        // Where it is, for the server's resume point and the watch clock: once the stream is ready,
        // then every REPORT_EVERY. Not after the end or an error.
        StartedEffect(controller, kept.streams.playing, failure, ended) {
            val player = controller?.player
            if (player != null && kept.streams.playing != null && failure == null && !ended) {
                while (player.playbackState != MediaPlayer.STATE_READY) delay(READY_POLL)
                while (true) {
                    reportOf(kept, player)?.let(reporter::playing)
                    delay(REPORT_EVERY)
                }
            }
        }
        WhileSetEffect(asking) { request ->
            val title = kept.item
            if (title != null) {
                val answer = loadPlayback.streams(title.id, request.picks)
                val problem = problemOf(answer)
                val playing = kept.streams.playing
                // The file playing already shows the picks: only the other ways to play are renewed.
                val inPlace = playing.takeIf { request.switched && it?.method == PlayMethod.DIRECT_PLAY }
                if (problem == null) {
                    val streams = if (inPlace != null) renewed(answer, inPlace, request.picks) else streamsOf(answer, title, request.picks, keep = playing)
                    kept = kept.copy(streams = streams)
                } else if (inPlace != null) {
                    // The others play the old picks, so they go.
                    kept = kept.copy(streams = Streams(listOf(inPlace), picks = request.picks))
                } else {
                    // Carries on as it was.
                    val before = kept.streams.picks
                    tracks.start(before)
                    library.saveChoice(title.id, choiceOf(title.versions, before.versionId, before.audioId, before.subtitleId))
                    notice = "Couldn't switch ${request.setting.name.lowercase()}: $problem"
                    controls = Controls(ControlsShown.ALL, controls.presses + 1)
                }
            }
            asking = null
        }
        WhileSetEffect(notice) {
            delay(NOTICE_FOR)
            notice = null
        }
        StartedEffect(controls, paused, optionsOpen, ended) {
            if (controls.shown != ControlsShown.HIDDEN && !paused && !optionsOpen && !ended) {
                delay(CONTROLS_FOR)
                controls = controls.copy(shown = ControlsShown.HIDDEN)
            }
        }

        StartedEffect(ended, optionsOpen) {
            if (ended && !optionsOpen) {
                delay(AFTER_END)
                navigator.back()
                kept.item?.let { title -> pageAfter(title, opened) }?.let { page -> navigator.push(page) }
            }
        }

        val eventSink = rememberEventSink<PlayerEvent> { event ->
            // Every way of going back is refused here once it's off; the rest is handled as usual.
            if (goesBack(event) && !TimeGrace.canRewind(clock.session.value)) {
                notice = rewindOffText(clock.session.value)
                controls = shownForNotice(controls)
            } else when (event) {
                is PlayerEvent.StreamSelected -> if (event.index in kept.streams.offered.indices) {
                    failure = null
                    kept = kept.copy(streams = kept.streams.copy(selected = event.index))
                }
                is PlayerEvent.OptionPicked -> {
                    val title = kept.item
                    if (title != null) {
                        tracks.pick(title, event.setting, event.id)
                        val picks = tracks.picks
                        if (picks != kept.streams.picks) {
                            // A directly played file has every track: another one needs no new stream.
                            val switched = switchesInPlace(title, event.setting, picks, kept.streams)
                            if (switched) {
                                kept = kept.copy(streams = kept.streams.copy(picks = picks))
                                val now = controller?.player?.let { player -> reportOf(kept, player) }
                                if (now != null) reporter.changed(now)
                            }
                            asking = Asking(picks, event.setting, switched)
                        } else if (asking?.switched == false) {
                            // Back to what's playing before the answer came.
                            asking = null
                        }
                    }
                }
                is PlayerEvent.PausedChanged -> {
                    paused = event.paused
                    controller?.player?.let { player -> reporter.paused(player.currentPosition.milliseconds, event.paused) }
                }
                // Swaps this player for the episode's (BACK still goes to where the first one started).
                // Without time for it, only leaves: the screen underneath says the time's up.
                PlayerEvent.NextEpisode, PlayerEvent.PreviousEpisode ->
                    (if (event == PlayerEvent.NextEpisode) kept.neighbours.next else kept.neighbours.previous)?.let { episode ->
                        val allowed = mayPlay(episode, clock.session.value)
                        navigator.back()
                        if (allowed) navigator.push(playerFor(episode, opened))
                    }
                is PlayerEvent.TapePressed -> controller?.tapePressed(event.direction)
                is PlayerEvent.Skip -> controller?.player?.let { player -> if (event.forward) player.seekForward() else player.seekBack() }
                PlayerEvent.PreviousChapter -> controller?.player?.seekToPreviousChapter(chapterStartsOf(kept.item))
                PlayerEvent.PlayAgain -> controller?.player?.let { player ->
                    player.seekToDefaultPosition()
                    player.play()
                }
                PlayerEvent.PlayNormally -> controller?.playNormally()
                PlayerEvent.Ended -> if (!ended) {
                    // A tape stops at its end.
                    controller?.playNormally()
                    ended = true
                    controls = Controls(ControlsShown.ALL, controls.presses + 1)
                    controller?.player?.let { player -> reporter.stop(player.currentPosition.milliseconds) }
                    clock.stopped()
                }
                PlayerEvent.Replaying -> ended = false
                is PlayerEvent.PlaybackFailed -> {
                    failure = failureText(event.errorCode)
                    controller?.player?.let { player -> reporter.stop(player.currentPosition.milliseconds) }
                    clock.stopped()
                }
                PlayerEvent.Retry -> if (failure != null) {
                    failure = null
                    paused = false
                    controller?.retry()
                }
                is PlayerEvent.ShowControls -> controls = Controls(event.controls, controls.presses + 1)
                PlayerEvent.HideControls -> controls = controls.copy(shown = ControlsShown.HIDDEN)
                is PlayerEvent.OptionsShown -> optionsOpen = event.open
                is PlayerEvent.ReportBadEnding -> kept.item?.let { title ->
                    // Saved even if the screen goes; the email follows in the background.
                    endingReports.report(title, event.positionMs, onSaved = endingReportEmails::sendUnsent)
                    notice = "Thanks: the ending of ${title.name} is reported"
                }
            }
        }

        val (shown, loadError, streams, neighbours) = kept
        val error = failure ?: loadError
        val playing = streams.playing
        val player = controller?.player
        return Screen(
            PlayerState(
                loadingMessage = rememberLoadingMessage(phrases, Destination.Playback, active.kind.boardAccent(), loading = shown == null && error == null),
                error = error,
                canRetry = failure != null,
                // Ready once there's something to play: the item, and at least one stream.
                nowPlaying = if (shown == null || playing == null || player == null || failure != null) null
                else remember(shown, streams, tracks.picks, player, startMs) { nowPlayingOf(shown, streams, playing, tracks.picks, player, startMs) }.copy(
                    hasNextEpisode = neighbours.next?.let { episode -> mayPlay(episode, session) } == true,
                    hasPreviousEpisode = rewindAllowed && neighbours.previous?.let { episode -> mayPlay(episode, session) } == true,
                    rewindAllowed = rewindAllowed,
                    scan = scan,
                    ended = ended,
                    notice = notice,
                    controls = controls.shown,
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

    /** Whether [episode] may be started now: the time isn't over, and what's left of it fits. */
    private fun mayPlay(episode: MediaItem, session: WatchSession): Boolean {
        val length = episode.runtime?.let { length -> (length - (episode.userData.resumePosition ?: Duration.ZERO)).coerceAtLeast(Duration.ZERO) }
        return session !is WatchSession.Ended && clock.fits(length ?: Duration.INFINITE)
    }

    /** Whether [event] moves to an earlier position (or an earlier episode). */
    private fun goesBack(event: PlayerEvent): Boolean = when (event) {
        is PlayerEvent.TapePressed -> event.direction == TapeDirection.REWIND
        is PlayerEvent.Skip -> !event.forward
        PlayerEvent.PreviousChapter, PlayerEvent.PreviousEpisode, PlayerEvent.PlayAgain -> true
        else -> false
    }

    private fun rewindOffText(session: WatchSession): String = when (session) {
        is WatchSession.Ended -> "Rewind is off: time's up"
        is WatchSession.Active -> "Rewind is off: less than ${TimeGrace.REWIND_BUFFER.inWholeMinutes} minutes left"
    }

    /** The notice is part of the controls: hidden ones show the title and time. */
    private fun shownForNotice(controls: Controls): Controls =
        Controls(maxOf(controls.shown, ControlsShown.TIMELINE), controls.presses + 1)

    private fun chapterStartsOf(item: MediaItem?): List<Long> = item?.chapters.orEmpty().map { it.start.inWholeMilliseconds }.sorted()

    /** What's playing and where it is, to report (the reporter says which event it is); null before there's anything. */
    private fun reportOf(kept: Kept, player: MediaPlayer): PlaybackReport? {
        val title = kept.item ?: return null
        val playing = kept.streams.playing ?: return null
        val picks = kept.streams.picks
        return PlaybackReport(
            itemId = title.id,
            event = PlaybackEvent.PROGRESS,
            position = player.currentPosition.milliseconds,
            duration = title.runtime,
            paused = !player.playWhenReady,
            stream = playing,
            versionId = picks.versionId ?: title.versions.firstOrNull()?.id,
            audioId = picks.audioId,
            subtitleId = picks.subtitleId,
        )
    }

    /** The server's answer: the first plays, unless one is the same kind as [keep] (what was playing before a pick). */
    private fun streamsOf(answer: ApiResult<List<PlaybackStream>>, title: MediaItem, picks: Picks, keep: PlaybackStream? = null): Streams {
        val fromServer = needsServerStream(title, picks)
        val offered = answer.contentOrNull().orEmpty()
            .let { streams -> if (fromServer) streams.sortedBy { it.method == PlayMethod.DIRECT_PLAY } else streams }
        val wanted = keep?.takeUnless { fromServer && it.method == PlayMethod.DIRECT_PLAY }
        val same = offered.indexOfFirst { it.method == wanted?.method && it.format == wanted?.format }
        return Streams(offered, selected = same.coerceAtLeast(0), picks = picks)
    }

    /** The server's new answer, keeping [playing] (the file as it is, with its play session) in the file's place. */
    private fun renewed(answer: ApiResult<List<PlaybackStream>>, playing: PlaybackStream, picks: Picks): Streams {
        val fresh = answer.contentOrNull().orEmpty().map { if (it.method == PlayMethod.DIRECT_PLAY) playing else it }
        val offered = if (playing in fresh) fresh else listOf(playing) + fresh
        return Streams(offered, selected = offered.indexOf(playing), picks = picks)
    }

    /** Whether the playing file can simply play [picks] after [setting] changed: the same version, directly played. */
    private fun switchesInPlace(title: MediaItem, setting: PlaybackSetting, picks: Picks, streams: Streams): Boolean =
        setting != PlaybackSetting.Version &&
            streams.playing?.method == PlayMethod.DIRECT_PLAY &&
            streams.picks.versionId == picks.versionId &&
            !needsServerStream(title, picks)

    /**
     * A separate subtitle file the player can't load (an image one) isn't part of a directly played
     * file. Plex's own stream carries the picked one, so it goes first there.
     */
    private fun needsServerStream(title: MediaItem, picks: Picks): Boolean = active.kind == ServerKind.PLEX && hasUnloadableSubtitles(title, picks)

    private fun hasUnloadableSubtitles(title: MediaItem, picks: Picks): Boolean =
        subtitlesOf(title, picks)?.let { it.isExternal && it.toSidecar() == null } == true

    private fun subtitlesOf(title: MediaItem, picks: Picks): SubtitleTrack? =
        versionOf(title, picks)?.subtitles?.firstOrNull { it.id == picks.subtitleId }

    /** The picked subtitle file to load with a directly played stream (a server stream brings its own). */
    private fun sidecarOf(title: MediaItem?, streams: Streams): SidecarSubtitle? =
        if (title == null || streams.playing?.method != PlayMethod.DIRECT_PLAY) null else subtitlesOf(title, streams.picks)?.toSidecar()

    private fun versionOf(title: MediaItem, picks: Picks): MediaVersion? =
        title.versions.firstOrNull { it.id == picks.versionId } ?: title.versions.firstOrNull()

    /** Why playback stopped, in plain words. */
    private fun failureText(errorCode: Int): String = when (errorCode) {
        PlaybackException.ERROR_CODE_IO_BAD_HTTP_STATUS, PlaybackException.ERROR_CODE_IO_FILE_NOT_FOUND -> "The server couldn't send this"
        PlaybackException.ERROR_CODE_TIMEOUT, in READING_ERRORS -> "The server stopped answering"
        in PLAYING_ERRORS -> "This file can't be played on this TV"
        else -> "Playback stopped unexpectedly"
    }

    /** Why nothing can play, or null. */
    private fun problemOf(answer: ApiResult<List<PlaybackStream>>): String? = when (answer) {
        is ApiResult.Error -> answer.type.message
        is ApiResult.Content -> "The server has no way to play this here".takeIf { answer.value.isEmpty() }
    }

    /** The title, the picks as the details page's chips word them, the settings, and where the tracks are. */
    private fun nowPlayingOf(item: MediaItem, streams: Streams, playing: PlaybackStream, picks: Picks, player: MediaPlayer, startMs: Long): NowPlaying {
        val choices = playbackChoicesOf(item.versions, picks.versionId, picks.audioId, picks.subtitleId)
        // Said, not left to be wondered about: a separate subtitle file that can't go over a directly played one.
        val notShown = playing.method == PlayMethod.DIRECT_PLAY && hasUnloadableSubtitles(item, picks)
        val chips = listOfNotNull(
            choices[PlaybackSetting.Version]?.selected?.short,
            choices[PlaybackSetting.Audio]?.selected?.short,
            choices[PlaybackSetting.Subtitles]?.selected?.short?.let { short ->
                when {
                    picks.subtitleId == null -> "Subtitles off"
                    notShown -> "$short (separate file, can't be shown)"
                    else -> short
                }
            },
        )
        // The tracks to play in the file are the ones these streams were asked for.
        val inFile = streams.picks
        val version = versionOf(item, inFile)
        // Inside the file, the tracks are in the server's order: the picked one's place among them
        // is its place in the player's list (subtitles in separate files aren't in the file).
        val audioPosition = version?.audio?.indexOfFirst { it.id == inFile.audioId }?.takeIf { it >= 0 }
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
            chapterStartsMs = chapterStartsOf(item),
            streamOptions = streams.offered.map { StreamOption(it.label(), it.detail(), selected = it == playing) },
            player = player,
            settings = choices,
            audioPosition = audioPosition,
            subtitlePosition = embeddedSubtitles.indexOfFirst { it.id == inFile.subtitleId }.takeIf { it >= 0 },
            subtitlesOff = inFile.subtitleId == null,
            sidecarSubtitle = sidecarOf(item, streams),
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
