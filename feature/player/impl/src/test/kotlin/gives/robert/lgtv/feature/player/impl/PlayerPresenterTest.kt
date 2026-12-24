package gives.robert.lgtv.feature.player.impl

import androidx.media3.common.Player as MediaPlayer
import gives.robert.lgtv.data.email.api.EndingReportEmails
import gives.robert.lgtv.data.library.api.EndingReports
import gives.robert.lgtv.data.library.api.LibraryRepository
import gives.robert.lgtv.feature.moviedetails.api.MovieDetails
import gives.robert.lgtv.feature.player.api.Player
import gives.robert.lgtv.navigation.RecordingNavigator
import gives.robert.lgtv.navigation.RecordingNavigator.Call.Back
import gives.robert.lgtv.navigation.RecordingNavigator.Call.Push
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.library.AudioTrack
import gives.robert.lgtv.sdk.api.library.ItemType
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.api.library.MediaVersion
import gives.robert.lgtv.sdk.api.library.PlayMethod
import gives.robert.lgtv.sdk.api.library.PlaybackStream
import gives.robert.lgtv.sdk.api.library.StreamFormat
import gives.robert.lgtv.testing.FakeLibraryApi
import gives.robert.lgtv.testing.FakeLibraryRepository
import gives.robert.lgtv.testing.TestEntry
import gives.robert.lgtv.testing.TestSession
import gives.robert.lgtv.testing.runPresenter
import gives.robert.lgtv.ui.loading.DefaultLoadingPhrases
import gives.robert.lgtv.ui.playback.PlaybackSetting
import java.lang.reflect.Proxy
import kotlin.time.Duration.Companion.seconds
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.After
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
        var positionMs = 0L
        var closed = false
        override val scan = MutableStateFlow<TapeScan?>(null)
        override val player = Proxy.newProxyInstance(javaClass.classLoader, arrayOf(MediaPlayer::class.java)) { proxy, method, args ->
            when (method.name) {
                "getCurrentPosition" -> positionMs
                "hashCode" -> System.identityHashCode(proxy)
                "equals" -> proxy === args[0]
                "toString" -> "player"
                else -> null
            }
        } as MediaPlayer

        override fun play(stream: PlaybackStream, startMs: Long, title: String, artworkUrl: String?) { played += stream.url to startMs }
        override fun tapePressed(direction: TapeDirection) { scan.value = TapeScan.after(scan.value, direction) }
        override fun playNormally() { scan.value = null }
        override fun close() { closed = true }
    }

    private fun library(item: MediaItem = film, streams: ApiResult<List<PlaybackStream>> = ApiResult.Content(listOf(direct, transcode))) = FakeLibraryRepository(
        FakeLibraryApi(details = ApiResult.Content(item), episodes = ApiResult.Content(listOf(first, second)), nextEpisode = ApiResult.Content(null), possibleStreams = streams),
    )

    private fun presenter(library: LibraryRepository) = PlayerPresenter(
        TestSession,
        library,
        LoadPlayback(library),
        DefaultLoadingPhrases(),
        { FakeController().also { made += it } },
        endingReports = object : EndingReports { override suspend fun report(item: MediaItem, positionMs: Long) = Unit },
        endingReportEmails = object : EndingReportEmails { override fun sendUnsent() = Unit },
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
    fun theTapeShowsWhileItRuns() = runTest {
        val running = runPresenter(presenter(library()), navigator, key = key)
        running.send(PlayerEvent.TapePressed(TapeDirection.FAST_FORWARD))
        assertEquals("▶▶ 1.5×", running.state.nowPlaying!!.scan!!.label)
        running.send(PlayerEvent.PlayNormally)
        assertNull(running.state.nowPlaying!!.scan)
    }
}
