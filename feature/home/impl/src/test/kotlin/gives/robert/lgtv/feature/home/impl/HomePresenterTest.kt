package gives.robert.lgtv.feature.home.impl

import gives.robert.lgtv.testing.TestSession
import gives.robert.lgtv.sdk.session.PrimaryAccountOwner
import gives.robert.lgtv.sdk.session.SubAccountLook
import gives.robert.lgtv.sdk.session.SubProfile
import gives.robert.lgtv.sdk.session.SubAccountSession
import org.junit.Assert.assertTrue
import gives.robert.lgtv.testing.FakeLibraryRepository
import gives.robert.lgtv.testing.FakeWatchClock
import gives.robert.lgtv.feature.player.api.Player
import gives.robert.lgtv.sdk.api.library.UserData
import kotlin.time.Duration.Companion.minutes
import app.cash.molecule.RecompositionMode
import app.cash.molecule.moleculeFlow
import app.cash.turbine.test
import gives.robert.lgtv.feature.main.api.SharedEvents
import gives.robert.lgtv.navigation.RecordingNavigator
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.library.ItemType
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.api.library.ShelfKey
import gives.robert.lgtv.testing.FakeLibraryApi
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

class HomePresenterTest {

    // updateInternal applies on Dispatchers.Main; unit tests have no Android main thread.
    @Before
    fun setMain() = Dispatchers.setMain(UnconfinedTestDispatcher())

    @After
    fun resetMain() = Dispatchers.resetMain()

    private val dune = MediaItem("1", "Dune", 2021, ItemType.MOVIE, libraryId = null)
    private val arrival = MediaItem("2", "Arrival", 2016, ItemType.MOVIE, libraryId = null)

    @Test
    fun startLoadsTheShelvesInOrder() = runTest {
        val shelves = mapOf(ShelfKey.CONTINUE_WATCHING to listOf(dune), ShelfKey.LATEST to listOf(arrival))
        val presenter = HomePresenter(active = TestSession, library = FakeLibraryRepository(
            FakeLibraryApi(
                home = ApiResult.Content(shelves),
                favorites = ApiResult.Content(emptyList()),
                randomItems = ApiResult.Content(emptyList()),
            ),
        ), phrases = DefaultLoadingPhrases(), clock = FakeWatchClock())
        val events = Channel<SharedEvents>(Channel.UNLIMITED)
        moleculeFlow(RecompositionMode.Immediate) { presenter.present(events.receiveAsFlow(), RecordingNavigator()) }.test {
            val first = awaitItem()
            assertEquals("Home", first.title)
            // onStart's load fills the shelves, without any event from the screen.
            var state = first
            while (!state.opened) state = awaitItem()
            assertEquals(shelves, state.shelves.mapValues { (_, items) -> items.map { it.mediaItem } })
            // Display order is the server's order.
            assertEquals(listOf(ShelfKey.CONTINUE_WATCHING, ShelfKey.LATEST), state.shelves.keys.toList())
            assertEquals(null, state.error)
            // Spotlight: what to continue first, then the newest.
            assertEquals(listOf(dune, arrival), state.spotlight.map { it.mediaItem })
            cancelAndIgnoreRemainingEvents()
        }
    }

    @Test
    fun anEpisodePlaysFromWhereItStopped() = runTest {
        val episode = MediaItem("e1", "Pilot", 2020, ItemType.EPISODE, libraryId = null, userData = UserData(resumePosition = 12.minutes))
        val presenter = HomePresenter(active = TestSession, library = FakeLibraryRepository(
            FakeLibraryApi(
                home = ApiResult.Content(mapOf(ShelfKey.CONTINUE_WATCHING to listOf(episode))),
                favorites = ApiResult.Content(emptyList()),
                randomItems = ApiResult.Content(emptyList()),
            ),
        ), phrases = DefaultLoadingPhrases(), clock = FakeWatchClock())
        val navigator = RecordingNavigator()
        moleculeFlow(RecompositionMode.Immediate) { presenter.present(Channel<SharedEvents>().receiveAsFlow(), navigator) }.test {
            var state = awaitItem()
            while (!state.opened) state = awaitItem()
            state.spotlight.single().onclick()
            while (navigator.calls.isEmpty()) awaitItem()
            cancelAndIgnoreRemainingEvents()
        }
        assertEquals(listOf(RecordingNavigator.Call.Push(Player("e1", null, null, null, startMs = 12.minutes.inWholeMilliseconds))), navigator.calls)
    }

    @Test
    fun theGridLookPlaysOnOkAndOnlyShowsWhatFits() = runTest {
        val movies = (1..20).map { MediaItem("m$it", "Movie $it", 2020, ItemType.MOVIE, libraryId = null, runtime = (40 + it).minutes) }
        val episodes = (1..20).map { MediaItem("e$it", "Episode $it", 2020, ItemType.EPISODE, libraryId = null, runtime = 22.minutes) }
        val clock = FakeWatchClock(left = 50.minutes)
        val grid = SubAccountSession(TestSession as PrimaryAccountOwner, SubProfile("sub-1", "Sam", maxAge = 8, look = SubAccountLook.GRID, timed = true, allowance = 90.minutes))
        val library = FakeLibraryApi(favorites = ApiResult.Content(emptyList()), randomItems = ApiResult.Content(movies), randomEpisodes = ApiResult.Content(episodes))
        val presenter = HomePresenter(
            active = grid,
            library = FakeLibraryRepository(library),
            phrases = DefaultLoadingPhrases(),
            clock = clock,
        )
        val navigator = RecordingNavigator()
        moleculeFlow(RecompositionMode.Immediate) { presenter.present(Channel<SharedEvents>().receiveAsFlow(), navigator) }.test {
            var state = awaitItem()
            while (state.grid == null) state = awaitItem()
            val tiles = state.grid!!
            assertEquals(25, tiles.size)
            // Only what fits in 50 minutes: no movie over 50 minutes; shortest first.
            assertTrue(tiles.all { it.mediaItem.runtime!! <= 50.minutes })
            assertEquals(tiles.sortedBy { it.mediaItem.runtime }, tiles)
            assertTrue(state.onSearch != null)
            tiles.first().onClick()
            while (navigator.calls.isEmpty()) awaitItem()
            cancelAndIgnoreRemainingEvents()
        }
        assertEquals(listOf(RecordingNavigator.Call.Push(Player("e1", null, null, null, startMs = 0)).destination::class), navigator.calls.map { (it as RecordingNavigator.Call.Push).destination::class })
        assertEquals(emptyList<String>(), clock.ended)
    }
}
