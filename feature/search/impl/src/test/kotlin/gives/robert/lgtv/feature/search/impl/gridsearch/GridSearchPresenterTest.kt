package gives.robert.lgtv.feature.search.impl.gridsearch

import app.cash.turbine.test
import gives.robert.lgtv.data.library.api.EndReason
import gives.robert.lgtv.data.library.api.WatchSession
import gives.robert.lgtv.feature.accounts.api.Accounts
import gives.robert.lgtv.feature.player.api.Player
import gives.robert.lgtv.navigation.RecordingNavigator
import gives.robert.lgtv.navigation.RecordingNavigator.Call.GoTo
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.library.ItemType
import gives.robert.lgtv.sdk.api.library.LibraryApi
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.testing.FakeLibraryApi
import gives.robert.lgtv.testing.FakeLibraryRepository
import gives.robert.lgtv.testing.FakeWatchClock
import gives.robert.lgtv.testing.LatestSink
import gives.robert.lgtv.testing.TestDispatchers
import gives.robert.lgtv.testing.TestEntry
import gives.robert.lgtv.testing.presenterFlow
import gives.robert.lgtv.testing.runPresenter
import gives.robert.lgtv.testing.states
import gives.robert.lgtv.ui.message
import kotlin.time.Duration.Companion.milliseconds
import kotlin.time.Duration.Companion.minutes
import kotlin.time.Duration.Companion.seconds
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Test

class GridSearchPresenterTest {

    @Before
    fun setMain() = Dispatchers.setMain(UnconfinedTestDispatcher())

    @After
    fun resetMain() = Dispatchers.resetMain()

    @Test
    fun timeUpBlocksThePageAndOkGoesToAccounts() = runTest {
        val events = LatestSink<GridSearchEvent>()
        val clock = FakeWatchClock(left = 5.minutes)
        val navigator = RecordingNavigator()
        val presenter = GridSearchPresenter(SearchPlayableTitles(FakeLibraryRepository(), clock, TestDispatchers()), clock)
        presenterFlow(presenter, navigator).states(events).test {
            var state = awaitItem()
            assertEquals(null, state.timeUp)
            clock.session.value = WatchSession.Ended(EndReason.NO_TIME_LEFT)
            while (state.timeUp == null) state = awaitItem()
            assertEquals(EndReason.NO_TIME_LEFT, state.timeUp)
            // Nothing ends until OK.
            assertEquals(emptyList<String>(), clock.ended)
            events(GridSearchEvent.TimeUpOk)
            cancelAndIgnoreRemainingEvents()
        }
        assertEquals(listOf("Time's up. There's no time left to watch."), clock.ended)
        assertEquals(listOf(GoTo(Accounts)), navigator.calls)
    }

    private val dune = MediaItem("m1", "Dune", 2021, ItemType.MOVIE, libraryId = null, runtime = 90.minutes)

    private fun searching(library: FakeLibraryApi) = GridSearchPresenter(SearchPlayableTitles(FakeLibraryRepository(library), FakeWatchClock(), TestDispatchers()), FakeWatchClock())

    @Test
    fun searchesOnceTypingPausesAndPlaysInPlaceOfThisScreen() = runTest {
        val library = FakeLibraryApi(search = ApiResult.Content(listOf(dune)))
        val navigator = RecordingNavigator()
        val running = runPresenter(searching(library), navigator)
        assertEquals("Type a name: a film, a show, an episode", running.state.message)

        running.send(GridSearchEvent.QueryChanged("du"))
        advanceTimeBy(200.milliseconds)
        running.send(GridSearchEvent.QueryChanged("dun"))
        advanceTimeBy(500.milliseconds)
        assertEquals(listOf("dun"), library.searches)
        assertEquals(listOf(dune), running.state.results)
        assertEquals(null, running.state.message)

        running.send(GridSearchEvent.Play(dune))
        assertEquals(listOf(RecordingNavigator.Call.Back, RecordingNavigator.Call.Push(Player("m1", null, null, null, startMs = 0))), navigator.calls)
    }

    @Test
    fun whatNoLongerFitsSaysSoAndDoesntPlay() = runTest {
        val navigator = RecordingNavigator()
        val clock = FakeWatchClock(left = 5.minutes)
        val running = runPresenter(GridSearchPresenter(SearchPlayableTitles(FakeLibraryRepository(), clock, TestDispatchers()), clock), navigator)

        running.send(GridSearchEvent.Play(dune))

        assertEquals("Not enough time left for this one", running.state.notice)
        assertEquals(emptyList<RecordingNavigator.Call>(), navigator.calls)
    }

    @Test
    fun onlyTheFirstShowsGiveTheirEpisodes() = runTest {
        val shows = (1..8).map { number -> MediaItem("s$number", "Show $number", 2020, ItemType.SERIES, libraryId = null) }
        val asked = mutableListOf<String>()
        val library = object : LibraryApi by FakeLibraryApi(search = ApiResult.Content(shows)) {
            override suspend fun episodes(seriesId: String): ApiResult<List<MediaItem>> {
                asked += seriesId
                return ApiResult.Content(listOf(MediaItem("e-$seriesId", "Pilot", 2020, ItemType.EPISODE, libraryId = null, runtime = 22.minutes)))
            }
        }

        val found = SearchPlayableTitles(FakeLibraryRepository(library), FakeWatchClock(), TestDispatchers())("show")

        assertEquals(listOf("s1", "s2", "s3", "s4", "s5"), asked)
        assertEquals(listOf("e-s1", "e-s2", "e-s3", "e-s4", "e-s5"), (found as ApiResult.Content).value.map { item -> item.id })
    }

    @Test
    fun deletingBackToOneLetterStopsTheSearch() = runTest {
        val library = FakeLibraryApi(search = ApiResult.Content(listOf(dune)))
        val running = runPresenter(searching(library), RecordingNavigator())
        running.send(GridSearchEvent.QueryChanged("du"))
        advanceTimeBy(200.milliseconds)
        running.send(GridSearchEvent.QueryChanged("d"))
        advanceTimeBy(2.seconds)
        assertEquals(emptyList<String>(), library.searches)
        assertEquals(null, running.state.results)
    }

    @Test
    fun comingBackKeepsTheResultsWithoutSearchingAgain() = runTest {
        val library = FakeLibraryApi(search = ApiResult.Content(listOf(dune)))
        val entry = TestEntry()
        val running = runPresenter(searching(library), RecordingNavigator(), entry = entry)
        running.send(GridSearchEvent.QueryChanged("dune"))
        advanceTimeBy(1.seconds)

        val back = runPresenter(searching(library), RecordingNavigator(), entry = entry)
        advanceTimeBy(1.seconds)
        assertEquals(listOf(dune), back.state.results)
        assertEquals("dune", back.state.query)
        assertEquals(1, library.searches.size)
    }
}
