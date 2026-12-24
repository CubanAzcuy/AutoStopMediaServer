package gives.robert.lgtv.feature.moviedetails.impl.overview

import gives.robert.lgtv.data.library.api.ItemChoice
import gives.robert.lgtv.data.library.api.LibraryRepository
import gives.robert.lgtv.data.library.api.WatchClock
import gives.robert.lgtv.feature.moviedetails.api.TitleOverview
import gives.robert.lgtv.feature.moviedetails.impl.details.DetailsAction
import gives.robert.lgtv.feature.player.api.Player
import gives.robert.lgtv.navigation.RecordingNavigator
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.library.AudioTrack
import gives.robert.lgtv.sdk.api.library.ItemType
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.api.library.MediaVersion
import gives.robert.lgtv.sdk.api.library.UserData
import gives.robert.lgtv.testing.FakeCommonSenseRatings
import gives.robert.lgtv.testing.FakeLibraryApi
import gives.robert.lgtv.testing.FakeLibraryRepository
import gives.robert.lgtv.testing.FakeWatchClock
import gives.robert.lgtv.testing.TestSession
import gives.robert.lgtv.testing.runPresenter
import gives.robert.lgtv.ui.loading.DefaultLoadingPhrases
import kotlin.time.Duration.Companion.minutes
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Test

class TitleOverviewPresenterTest {
    @Before
    fun setMain() = Dispatchers.setMain(UnconfinedTestDispatcher())

    @After
    fun resetMain() = Dispatchers.resetMain()

    private val version = MediaVersion("v1", "1080p", audio = listOf(AudioTrack("1", "eng", isDefault = true), AudioTrack("2", "jpn")))
    private val bluey = MediaItem("s1", "Bluey", 2018, ItemType.SERIES, libraryId = null)
    private val first = MediaItem("e1", "Magic Xylophone", 2018, ItemType.EPISODE, libraryId = null, seasonNumber = 1, episodeNumber = 1, userData = UserData(played = true), versions = listOf(version))
    private val second = MediaItem("e2", "Hospital", 2018, ItemType.EPISODE, libraryId = null, seasonNumber = 1, episodeNumber = 2, versions = listOf(version))

    @Test
    fun aShowPlaysItsNextEpisodeWithTheAccountsPicks() = runTest {
        val library = FakeLibraryRepository(FakeLibraryApi(details = ApiResult.Content(bluey), episodes = ApiResult.Content(listOf(first, second))))
        library.choices["e2"] = ItemChoice("v1", "2", "jpn", null, null)
        val navigator = RecordingNavigator()
        val running = runPresenter(presenter(library), navigator, key = TitleOverview("s1"))
        assertEquals(listOf("Play S1 · E2", "Add to favourites"), running.state.buttons.map { it.label })
        running.send(TitleOverviewEvent.ButtonClicked(DetailsAction.Play))
        assertEquals(listOf(RecordingNavigator.Call.Push(Player("e2", "v1", "2", null, startMs = 0, fromDetails = true))), navigator.calls)
    }

    @Test
    fun whatDoesntFitTheTimeLeftSaysSoAndDoesntPlay() = runTest {
        val film = MediaItem("m1", "Up", 2009, ItemType.MOVIE, libraryId = null, runtime = 96.minutes)
        val navigator = RecordingNavigator()
        val running = runPresenter(presenter(FakeLibraryRepository(FakeLibraryApi(details = ApiResult.Content(film))), FakeWatchClock(left = 30.minutes)), navigator, key = TitleOverview("m1"))
        assertEquals("Needs 96 min, only 30 min left", running.state.timeNote)
        running.send(TitleOverviewEvent.ButtonClicked(DetailsAction.Play))
        assertEquals(emptyList<RecordingNavigator.Call>(), navigator.calls)
    }

    private fun presenter(library: LibraryRepository, clock: WatchClock = FakeWatchClock()) =
        TitleOverviewPresenter(TestSession, library, LoadOverview(library), FakeCommonSenseRatings(), DefaultLoadingPhrases(), clock)
}
