package gives.robert.lgtv.feature.moviedetails.impl.overview

import app.cash.molecule.RecompositionMode
import app.cash.molecule.moleculeFlow
import app.cash.turbine.test
import gives.robert.lgtv.data.library.api.ItemChoice
import gives.robert.lgtv.feature.moviedetails.api.TitleOverview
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
import gives.robert.lgtv.testing.TestSession
import gives.robert.lgtv.testing.FakeWatchClock
import gives.robert.lgtv.ui.loading.DefaultLoadingPhrases
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.receiveAsFlow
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
        val presenter = TitleOverviewPresenter(TestSession, library, FakeCommonSenseRatings(), DefaultLoadingPhrases(), FakeWatchClock()).apply { navKey = TitleOverview("s1") }
        moleculeFlow(RecompositionMode.Immediate) { presenter.present(Channel<TitleOverviewEvent>().receiveAsFlow(), navigator) }.test {
            var state = awaitItem()
            while (state.info == null) state = awaitItem()
            assertEquals(listOf("Play S1 · E2", "Add to favourites"), state.buttons.map { it.label })
            state.buttons.first().onClick()
            while (navigator.calls.isEmpty()) awaitItem()
            cancelAndIgnoreRemainingEvents()
        }
        assertEquals(listOf(RecordingNavigator.Call.Push(Player("e2", "v1", "2", null, startMs = 0, fromDetails = true))), navigator.calls)
    }
}
