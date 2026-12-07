package gives.robert.lgtv.feature.shows.impl

import app.cash.molecule.RecompositionMode
import app.cash.molecule.moleculeFlow
import app.cash.turbine.ReceiveTurbine
import app.cash.turbine.test
import gives.robert.lgtv.feature.main.api.SharedEvents
import gives.robert.lgtv.navigation.RecordingNavigator
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.library.ItemType
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.testing.FakeLibraryApi
import gives.robert.lgtv.testing.FakeLibraryRepository
import gives.robert.lgtv.testing.TestSession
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
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Before
import org.junit.Test

class ShowsPresenterTest {

    private val first = MediaItem("1", "Arrival", 2016, ItemType.MOVIE, libraryId = null)
    private val second = MediaItem("2", "Dune", 2021, ItemType.MOVIE, libraryId = null)

    // updateInternal applies on Dispatchers.Main; unit tests have no Android main thread.
    @Before
    fun setMain() = Dispatchers.setMain(UnconfinedTestDispatcher())

    @After
    fun resetMain() = Dispatchers.resetMain()

    @Test
    fun startLoadsEverythingInOrder() = runTest {
        val presenter = ShowsPresenter(library(ApiResult.Content(listOf(first, second))), TestSession, DefaultLoadingPhrases())
        presenter.states {
            var state = awaitItem()
            assertNotNull(state.loadingMessage)
            while (state.items == null) state = awaitItem()
            assertEquals(listOf(first, second), state.items?.map { it.mediaItem })
            assertNull(state.loadingMessage)
            assertNull(state.error)
        }
    }

    private suspend fun ShowsPresenter.states(check: suspend ReceiveTurbine<ShowsState>.() -> Unit) {
        val events = Channel<SharedEvents>(Channel.UNLIMITED)
        moleculeFlow(RecompositionMode.Immediate) { present(events.receiveAsFlow(), RecordingNavigator()) }.test {
            check()
            cancelAndIgnoreRemainingEvents()
        }
    }

    /** A library that answers fetchAll with [collection]. */
    private fun library(collection: ApiResult<List<MediaItem>>) = FakeLibraryRepository(FakeLibraryApi(all = collection))
}
