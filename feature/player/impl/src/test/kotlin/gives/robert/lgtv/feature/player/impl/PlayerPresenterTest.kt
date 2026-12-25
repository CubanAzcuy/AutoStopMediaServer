package gives.robert.lgtv.feature.player.impl

import androidx.media3.common.MimeTypes
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player as MediaPlayer
import gives.robert.lgtv.data.email.api.EndingReportEmails
import gives.robert.lgtv.data.library.api.EndReason
import gives.robert.lgtv.data.library.api.LibraryRepository
import gives.robert.lgtv.data.library.api.WatchClock
import gives.robert.lgtv.data.library.api.WatchSession
import gives.robert.lgtv.feature.moviedetails.api.MovieDetails
import gives.robert.lgtv.feature.player.api.Player
import gives.robert.lgtv.navigation.RecordingNavigator
import gives.robert.lgtv.navigation.RecordingNavigator.Call.Back
import gives.robert.lgtv.navigation.RecordingNavigator.Call.Push
import gives.robert.lgtv.sdk.api.ApiError
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.library.Chapter
import gives.robert.lgtv.sdk.api.library.AudioTrack
import gives.robert.lgtv.sdk.api.library.ItemType
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.api.library.MediaVersion
import gives.robert.lgtv.sdk.api.library.PlayMethod
import gives.robert.lgtv.sdk.api.library.PlaybackEvent
import gives.robert.lgtv.sdk.api.library.PlaybackStream
import gives.robert.lgtv.sdk.api.library.StreamFormat
import gives.robert.lgtv.sdk.api.library.SubtitleTrack
import gives.robert.lgtv.testing.FakeEndingReports
import gives.robert.lgtv.testing.FakeLibraryApi
import gives.robert.lgtv.testing.FakeLibraryRepository
import gives.robert.lgtv.testing.FakeWatchClock
import gives.robert.lgtv.testing.TestEntry
import gives.robert.lgtv.testing.TestSession
import gives.robert.lgtv.testing.runPresenter
import gives.robert.lgtv.ui.loading.DefaultLoadingPhrases
import gives.robert.lgtv.ui.playback.PlaybackSetting
import java.lang.reflect.Proxy
import kotlin.time.Duration.Companion.minutes
import kotlin.time.Duration.Companion.seconds
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.After
import org.junit.Assert.assertFalse
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

@OptIn(ExperimentalCoroutinesApi::class)
class PlayerPresenterTest {

    // Effects run on Dispatchers.Main; unit tests have no Android main thread.
    @Before
    fun setMain() = Dispatchers.setMain(UnconfinedTestDispatcher())

    @After
    fun resetMain() = Dispatchers.resetMain()

    private val direct = PlaybackStream(PlayMethod.DIRECT_PLAY, StreamFormat.FILE, "http://den/direct")
    private val transcode = PlaybackStream(PlayMethod.TRANSCODE, StreamFormat.HLS, "http://den/transcode")
    private val version = MediaVersion("v1", "1080p", audio = listOf(AudioTrack("1", "eng", isDefault = true), AudioTrack("2", "jpn")))
    private val film = MediaItem("m1", "Akira", 1988, ItemType.MOVIE, libraryId = null, versions = listOf(version))
    private val first = MediaItem("e1", "Pilot", null, ItemType.EPISODE, libraryId = null, seriesId = "s1", versions = listOf(version))
    private val second = first.copy(id = "e2", name = "Second")

    private val made = mutableListOf<FakeController>()
    private val navigator = RecordingNavigator()

    /** Records what it's told to play; its player says it's at [positionMs]. */
    private class FakeController : PlaybackController {
        val played = mutableListOf<Pair<String, Long>>()
        val startedPaused = mutableListOf<Boolean>()
        val subtitles = mutableListOf<SidecarSubtitle?>()
        var positionMs = 0L
        var playWhenReady = false
        var retries = 0
        var closed = false
        override val scan = MutableStateFlow<TapeScan?>(null)
        override var rewindAllowed = true
        override val rewindRefused = MutableSharedFlow<Unit>(extraBufferCapacity = 1)
        override val player = Proxy.newProxyInstance(javaClass.classLoader, arrayOf(MediaPlayer::class.java)) { proxy, method, args ->
            when (method.name) {
                "getCurrentPosition" -> positionMs
                "getPlayWhenReady" -> playWhenReady
                "getPlaybackState" -> MediaPlayer.STATE_READY
                "seekBack" -> { positionMs -= 10_000; null }
                "seekForward" -> { positionMs += 10_000; null }
                "seekTo" -> { positionMs = args[0] as Long; null }
                "seekToDefaultPosition" -> { positionMs = 0; null }
                "hashCode" -> System.identityHashCode(proxy)
                "equals" -> proxy === args[0]
                "toString" -> "player"
                else -> null
            }
        } as MediaPlayer

        override fun play(stream: PlaybackStream, startMs: Long, title: String, artworkUrl: String?, startPaused: Boolean, subtitle: SidecarSubtitle?) {
            subtitles += subtitle
            played += stream.url to startMs
            startedPaused += startPaused
            playWhenReady = !startPaused
        }

        override fun retry() { retries++ }
        override fun tapePressed(direction: TapeDirection) { scan.value = TapeScan.after(scan.value, direction) }
        override fun playNormally() { scan.value = null }
        override fun close() { closed = true }
    }

    private fun library(
        item: MediaItem = film,
        streams: ApiResult<List<PlaybackStream>> = ApiResult.Content(listOf(direct, transcode)),
        next: MediaItem? = null,
    ) = FakeLibraryRepository(
        FakeLibraryApi(
            details = ApiResult.Content(item),
            nextEpisode = ApiResult.Content(next),
            previousEpisode = ApiResult.Content(first.takeIf { item.id == second.id }),
            possibleStreams = streams,
        ),
    )

    private val endingReports = FakeEndingReports()
    private var emailsSent = 0

    private fun presenter(library: LibraryRepository, clock: WatchClock = FakeWatchClock()) = PlayerPresenter(
        TestSession,
        library,
        LoadPlayback(library),
        DefaultLoadingPhrases(),
        { FakeController().also { made += it } },
        clock,
        endingReports = endingReports,
        endingReportEmails = object : EndingReportEmails {
            override fun sendUnsent() {
                emailsSent++
            }
        },
    )

    private val key = Player("m1", "v1", "1", null, startMs = 5_000, fromDetails = true)

    @Test
    fun playsTheBestStreamFromWhereTheRouteSays() = runTest {
        val running = runPresenter(presenter(library()), navigator, key = key)
        val playing = running.state.nowPlaying!!
        assertEquals("Akira", playing.title)
        assertEquals(listOf("Direct play", "Transcode (server)"), playing.streamOptions.map { it.label })
        assertEquals(listOf(direct.url to 5_000L), made.single().played)

        running.send(PlayerEvent.StreamSelected(1))
        assertEquals(transcode.url, made.single().played.last().first)
        assertEquals(transcode, running.state.nowPlaying!!.stream)
    }

    @Test
    fun anotherTrackStaysOnTheSameKindOfStreamAndIsRemembered() = runTest {
        val library = library()
        val running = runPresenter(presenter(library), navigator, key = key)
        running.send(PlayerEvent.StreamSelected(1))
        running.send(PlayerEvent.OptionPicked(PlaybackSetting.Audio, "2"))
        assertEquals(transcode, running.state.nowPlaying!!.stream)
        assertEquals("2", running.state.nowPlaying!!.settings[PlaybackSetting.Audio]!!.selectedId)
        assertEquals("2", library.choices["m1"]?.audioId)
    }

    @Test
    fun noStreamsSaysWhy() = runTest {
        val running = runPresenter(presenter(library(streams = ApiResult.Content(emptyList()))), navigator, key = key)
        assertEquals("The server has no way to play this here", running.state.error)
        assertNull(running.state.nowPlaying)
        assertNull(running.state.loadingMessage)
    }

    @Test
    fun leavingTheScreenClosesThePlayerAndComingBackCarriesOnFromThere() = runTest {
        val entry = TestEntry()
        val running = runPresenter(presenter(library()), navigator, key = key, entry = entry)
        made.single().positionMs = 90_000
        entry.cover()
        runCurrent()
        assertTrue(made.single().closed)

        entry.show()
        runCurrent()
        assertEquals(listOf(direct.url to 90_000L), made.last().played)
        assertEquals(made.last().player, running.state.nowPlaying!!.player)
    }

    @Test
    fun theEndLeavesOnceThePanelIsClosed() = runTest {
        val running = runPresenter(presenter(library()), navigator, key = key.copy(fromDetails = false))
        running.send(PlayerEvent.OptionsShown(open = true))
        running.send(PlayerEvent.Ended)
        advanceTimeBy(10.seconds)
        assertTrue(navigator.calls.isEmpty())
        assertTrue(running.state.nowPlaying!!.ended)

        running.send(PlayerEvent.OptionsShown(open = false))
        advanceTimeBy(2.seconds)
        assertTrue(navigator.calls.isEmpty())
        advanceTimeBy(2.seconds)
        assertEquals(listOf(Back, Push(MovieDetails("m1"))), navigator.calls)
    }

    @Test
    fun previousGoesToTheEpisodeBefore() = runTest {
        val running = runPresenter(presenter(library(item = second)), navigator, key = key.copy(itemId = "e2"))
        assertTrue(running.state.nowPlaying!!.hasPreviousEpisode)
        running.send(PlayerEvent.PreviousEpisode)
        assertEquals("e1", ((navigator.calls.last() as Push).destination as Player).itemId)
    }

    @Test
    fun reportsWhereItIsWhileShownAndStopsWithTheScreen() = runTest {
        val library = library()
        val clock = FakeWatchClock()
        val entry = TestEntry()
        runPresenter(presenter(library, clock), navigator, key = key, entry = entry)
        assertEquals(listOf(PlaybackEvent.STARTED), library.reports.map { it.event })

        advanceTimeBy(10.seconds)
        runCurrent()
        assertEquals(listOf(PlaybackEvent.STARTED, PlaybackEvent.PROGRESS), library.reports.map { it.event })

        made.single().positionMs = 90_000
        entry.cover()
        runCurrent()
        assertEquals(PlaybackEvent.STOPPED, library.reports.last().event)
        assertEquals(90.seconds, library.reports.last().position)
        assertEquals(1, clock.stops)

        advanceTimeBy(60.seconds)
        assertEquals(3, library.reports.size)
    }

    @Test
    fun pausedWhenLeftComesBackPaused() = runTest {
        val entry = TestEntry()
        runPresenter(presenter(library()), navigator, key = key, entry = entry)
        made.single().playWhenReady = false
        made.single().positionMs = 90_000
        entry.cover()
        runCurrent()
        entry.show()
        runCurrent()
        assertEquals(listOf(true), made.last().startedPaused)
        assertEquals(listOf(direct.url to 90_000L), made.last().played)
    }

    @Test
    fun anotherStreamEndsTheFirstSessionBeforeStartingItsOwn() = runTest {
        val library = library()
        val running = runPresenter(presenter(library), navigator, key = key)
        running.send(PlayerEvent.StreamSelected(1))
        assertEquals(
            listOf(PlaybackEvent.STARTED to direct, PlaybackEvent.STOPPED to direct, PlaybackEvent.STARTED to transcode),
            library.reports.map { it.event to it.stream },
        )
    }

    @Test
    fun anotherTrackInADirectlyPlayedFileDoesNotReload() = runTest {
        val library = library()
        val running = runPresenter(presenter(library), navigator, key = key)
        running.send(PlayerEvent.OptionPicked(PlaybackSetting.Audio, "2"))
        assertEquals(listOf(direct.url to 5_000L), made.single().played)
        assertEquals(1, running.state.nowPlaying!!.audioPosition)
        assertEquals(PlaybackEvent.PROGRESS, library.reports.last().event)
        assertEquals("2", library.reports.last().audioId)
    }

    @Test
    fun aFailedSwitchKeepsPlayingAndSaysSoForAWhile() = runTest {
        val library = library()
        val running = runPresenter(presenter(library), navigator, key = key)
        running.send(PlayerEvent.StreamSelected(1))
        library.library = FakeLibraryApi(possibleStreams = ApiResult.Error(ApiError.ServerError(500)))
        running.send(PlayerEvent.OptionPicked(PlaybackSetting.Audio, "2"))

        val playing = running.state.nowPlaying!!
        assertNull(running.state.error)
        assertEquals(transcode, playing.stream)
        assertEquals("1", playing.settings[PlaybackSetting.Audio]!!.selectedId)
        assertEquals("1", library.choices["m1"]?.audioId)
        assertTrue(playing.notice!!.startsWith("Couldn't switch audio: "))
        assertEquals(PlaybackEvent.STARTED, library.reports.last().event)

        advanceTimeBy(6.seconds)
        runCurrent()
        assertNull(running.state.nowPlaying!!.notice)
    }

    @Test
    fun aStreamThatFailsSaysWhyAndCanBeRetried() = runTest {
        val library = library()
        val running = runPresenter(presenter(library), navigator, key = key)
        running.send(PlayerEvent.PlaybackFailed(PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_FAILED))
        assertEquals("The server stopped answering", running.state.error)
        assertTrue(running.state.canRetry)
        assertNull(running.state.nowPlaying)
        assertEquals(PlaybackEvent.STOPPED, library.reports.last().event)

        advanceTimeBy(60.seconds)
        assertEquals(PlaybackEvent.STOPPED, library.reports.last().event)

        running.send(PlayerEvent.Retry)
        assertEquals(1, made.single().retries)
        assertNull(running.state.error)
        assertEquals(PlaybackEvent.STARTED, library.reports.last().event)
    }

    @Test
    fun seekingBackFromTheEndStaysInThePlayer() = runTest {
        val library = library()
        val running = runPresenter(presenter(library), navigator, key = key)
        running.send(PlayerEvent.Ended)
        assertEquals(PlaybackEvent.STOPPED, library.reports.last().event)
        advanceTimeBy(1.seconds)

        running.send(PlayerEvent.Replaying)
        advanceTimeBy(10.seconds)
        runCurrent()
        assertTrue(navigator.calls.isEmpty())
        assertTrue(!running.state.nowPlaying!!.ended)
        assertEquals(PlaybackEvent.PROGRESS, library.reports.last().event)
    }

    @Test
    fun theControlsHideAfterAWhileButNotWhilePaused() = runTest {
        val running = runPresenter(presenter(library()), navigator, key = key)
        running.send(PlayerEvent.ShowControls(ControlsShown.ALL))
        advanceTimeBy(6.seconds)
        runCurrent()
        assertEquals(ControlsShown.HIDDEN, running.state.nowPlaying!!.controls)

        running.send(PlayerEvent.PausedChanged(paused = true))
        running.send(PlayerEvent.ShowControls(ControlsShown.ALL))
        advanceTimeBy(20.seconds)
        runCurrent()
        assertEquals(ControlsShown.ALL, running.state.nowPlaying!!.controls)
    }

    @Test
    fun aNextEpisodeThatDoesNotFitOnlyLeavesThePlayer() = runTest {
        val long = second.copy(runtime = 60.minutes)
        val library = library(item = first, next = long)
        val running = runPresenter(presenter(library, FakeWatchClock(left = 30.minutes)), navigator, key = key.copy(itemId = "e1"))
        assertTrue(!running.state.nowPlaying!!.hasNextEpisode)

        running.send(PlayerEvent.NextEpisode)
        assertEquals(listOf<RecordingNavigator.Call>(Back), navigator.calls)
    }

    @Test
    fun noOtherEpisodeOnceTheTimeIsUp() = runTest {
        val clock = FakeWatchClock(left = 30.minutes)
        val short = second.copy(runtime = 20.minutes)
        val running = runPresenter(presenter(library(item = first, next = short), clock), navigator, key = key.copy(itemId = "e1"))
        assertTrue(running.state.nowPlaying!!.hasNextEpisode)

        clock.session.value = WatchSession.Ended(EndReason.NO_TIME_LEFT)
        runCurrent()
        // The title playing carries on.
        assertTrue(!running.state.nowPlaying!!.hasNextEpisode)
        running.send(PlayerEvent.NextEpisode)
        assertEquals(listOf<RecordingNavigator.Call>(Back), navigator.calls)
    }

    @Test
    fun aSubtitleFileIsLoadedWithADirectlyPlayedStream() = runTest {
        val external = SubtitleTrack("3", "eng", codec = "subrip", isExternal = true, url = "http://den/Subtitles/3/0/Stream.vtt")
        val withSubtitles = film.copy(versions = listOf(version.copy(subtitles = listOf(external))))
        val running = runPresenter(presenter(library(item = withSubtitles)), navigator, key = key)
        assertEquals(listOf<SidecarSubtitle?>(null), made.single().subtitles)

        running.send(PlayerEvent.OptionPicked(PlaybackSetting.Subtitles, "3"))
        val loaded = SidecarSubtitle("sidecar-3", external.url!!, MimeTypes.TEXT_VTT, "eng", null)
        assertEquals(loaded, made.single().subtitles.last())
        assertEquals(loaded, running.state.nowPlaying!!.sidecarSubtitle)
        assertEquals(direct, running.state.nowPlaying!!.stream)

        // The server's stream brings its own.
        running.send(PlayerEvent.StreamSelected(1))
        assertNull(made.single().subtitles.last())
    }

    @Test
    fun aBadEndingIsSavedThenEmailed() = runTest {
        val running = runPresenter(presenter(library()), navigator, key = key)
        running.send(PlayerEvent.ReportBadEnding(90_000))

        assertEquals(listOf("m1" to 90_000L), endingReports.reported)
        assertEquals(1, emailsSent)
        assertEquals("Thanks: the ending of Akira is reported", running.state.nowPlaying!!.notice)
    }

    @Test
    fun theTapeShowsWhileItRuns() = runTest {
        val running = runPresenter(presenter(library()), navigator, key = key)
        running.send(PlayerEvent.TapePressed(TapeDirection.FAST_FORWARD))
        assertEquals("▶▶ 1.5×", running.state.nowPlaying!!.scan!!.label)
        running.send(PlayerEvent.PlayNormally)
        assertNull(running.state.nowPlaying!!.scan)
    }

    @Test
    fun goingBackWorksWithPlentyOfTime() = runTest {
        val running = runPresenter(presenter(library(), FakeWatchClock(left = 30.minutes)), navigator, key = key)
        made.single().positionMs = 90_000
        running.send(PlayerEvent.Skip(forward = false))
        assertEquals(80_000L, made.single().positionMs)
        running.send(PlayerEvent.TapePressed(TapeDirection.REWIND))
        assertEquals("◀◀ 1.5×", running.state.nowPlaying!!.scan!!.label)
        assertNull(running.state.nowPlaying!!.notice)
        assertTrue(made.single().rewindAllowed)
    }

    @Test
    fun noGoingBackWithFiveMinutesLeft() = runTest {
        val chaptered = film.copy(chapters = listOf(Chapter(0.seconds, "One"), Chapter(60.seconds, "Two")))
        val running = runPresenter(presenter(library(item = chaptered), FakeWatchClock(left = 5.minutes)), navigator, key = key)
        made.single().positionMs = 90_000
        assertFalse(running.state.nowPlaying!!.rewindAllowed)
        assertFalse(made.single().rewindAllowed)

        running.send(PlayerEvent.Skip(forward = false))
        running.send(PlayerEvent.PreviousChapter)
        running.send(PlayerEvent.PlayAgain)
        running.send(PlayerEvent.TapePressed(TapeDirection.REWIND))
        assertEquals(90_000L, made.single().positionMs)
        assertNull(running.state.nowPlaying!!.scan)
        assertEquals("Rewind is off: less than 5 minutes left", running.state.nowPlaying!!.notice)
        assertEquals(ControlsShown.TIMELINE, running.state.nowPlaying!!.controls)

        advanceTimeBy(6.seconds)
        runCurrent()
        assertNull(running.state.nowPlaying!!.notice)
    }

    @Test
    fun noGoingBackOnceTheTimeIsUp() = runTest {
        val clock = FakeWatchClock(left = 30.minutes)
        val running = runPresenter(presenter(library(item = second), clock), navigator, key = key.copy(itemId = "e2"))
        clock.session.value = WatchSession.Ended(EndReason.NO_TIME_LEFT)
        runCurrent()
        made.single().positionMs = 90_000

        assertFalse(running.state.nowPlaying!!.hasPreviousEpisode)
        running.send(PlayerEvent.PreviousEpisode)
        running.send(PlayerEvent.Skip(forward = false))
        assertTrue(navigator.calls.isEmpty())
        assertEquals(90_000L, made.single().positionMs)
        assertEquals("Rewind is off: time's up", running.state.nowPlaying!!.notice)
    }

    @Test
    fun goingForwardStillWorksWhenRewindIsOff() = runTest {
        val running = runPresenter(presenter(library(), FakeWatchClock(left = 2.minutes)), navigator, key = key)
        made.single().positionMs = 90_000
        running.send(PlayerEvent.Skip(forward = true))
        assertEquals(100_000L, made.single().positionMs)
        running.send(PlayerEvent.TapePressed(TapeDirection.FAST_FORWARD))
        assertEquals("▶▶ 1.5×", running.state.nowPlaying!!.scan!!.label)
        assertNull(running.state.nowPlaying!!.notice)
    }

    @Test
    fun anUntimedAccountGoesBackAsBefore() = runTest {
        val running = runPresenter(presenter(library()), navigator, key = key)
        made.single().positionMs = 90_000
        running.send(PlayerEvent.Skip(forward = false))
        running.send(PlayerEvent.PlayAgain)
        assertEquals(0L, made.single().positionMs)
        assertTrue(running.state.nowPlaying!!.rewindAllowed)
        assertNull(running.state.nowPlaying!!.notice)
    }

    @Test
    fun aRunningRewindStopsWhenTheTimeGetsLow() = runTest {
        val clock = FakeWatchClock(left = 30.minutes)
        val running = runPresenter(presenter(library(), clock), navigator, key = key)
        running.send(PlayerEvent.TapePressed(TapeDirection.REWIND))
        clock.session.value = WatchSession.Active(minutesLeft = 5)
        runCurrent()
        assertNull(running.state.nowPlaying!!.scan)
        assertEquals("Rewind is off: less than 5 minutes left", running.state.nowPlaying!!.notice)
    }

    @Test
    fun aRefusedMediaKeyRewindSaysWhy() = runTest {
        val running = runPresenter(presenter(library(), FakeWatchClock(left = 2.minutes)), navigator, key = key)
        made.single().rewindRefused.tryEmit(Unit)
        runCurrent()
        assertEquals("Rewind is off: less than 5 minutes left", running.state.nowPlaying!!.notice)
    }
}
