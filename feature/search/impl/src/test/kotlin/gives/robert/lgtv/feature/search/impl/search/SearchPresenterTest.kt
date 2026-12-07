package gives.robert.lgtv.feature.search.impl.search

import app.cash.molecule.RecompositionMode
import app.cash.molecule.moleculeFlow
import app.cash.turbine.test
import gives.robert.lgtv.ai.api.ModelStatus
import gives.robert.lgtv.feature.main.api.SharedEvents
import gives.robert.lgtv.navigation.RecordingNavigator
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.library.ItemType
import gives.robert.lgtv.sdk.api.library.LibraryApi
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.session.SearchQuery
import gives.robert.lgtv.testing.FakeLanguageModel
import gives.robert.lgtv.testing.FakeLibraryApi
import gives.robert.lgtv.testing.FakeLibraryRepository
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

class SearchPresenterTest {

    // updateInternal applies on Dispatchers.Main; unit tests have no Android main thread.
    @Before
    fun setMain() = Dispatchers.setMain(UnconfinedTestDispatcher())

    @After
    fun resetMain() = Dispatchers.resetMain()

    private val remake = MediaItem("1", "The Martian", 1998, ItemType.MOVIE, libraryId = null)
    private val martian = MediaItem("2", "The Martian", 2015, ItemType.MOVIE, libraryId = null)
    private val spoken = "matt damon grows potatoes on mars"

    @Test
    fun aSpokenDescriptionIsTurnedIntoATitleFirst() = runTest {
        val library = FakeLibraryApi(search = ApiResult.Content(listOf(remake, martian)))
        val model = FakeLanguageModel(reply = "1. **The Martian (2015)**\n2. Red Planet (2000)")
        val query = SearchQuery()
        val presenter = SearchPresenter(FakeLibraryRepository(library), query, model)
        moleculeFlow(RecompositionMode.Immediate) { presenter.present(Channel<SharedEvents>().receiveAsFlow(), RecordingNavigator()) }.test {
            awaitItem()
            query.update(spoken, submitted = true, spoken = true)
            var state = awaitItem()
            while (state.results == null) state = awaitItem()
            // The model got the description; the server got its title.
            assertTrue(model.instructions.single().endsWith("Description: $spoken\nAnswer:\n"))
            // Each guess searched; their results merged, each title once.
            assertEquals(setOf("The Martian", "Red Planet"), library.searches.toSet())
            val results = state.results!!
            assertEquals("Best matches", results.heading)
            assertEquals("You said: “$spoken”", results.heard)
            assertEquals("Looked for: The Martian (2015) · Red Planet (2000)", results.guesses)
            // The first guess's year comes first.
            assertEquals(listOf(martian, remake), results.items.map { it.mediaItem })
            cancelAndIgnoreRemainingEvents()
        }
    }

    @Test
    fun theWaitingSearchGoesThroughTheModelOnceItArrives() = runTest {
        val library = FakeLibraryApi(search = ApiResult.Content(listOf(remake, martian)))
        val model = FakeLanguageModel(reply = "The Martian (2015)", initialStatus = ModelStatus.NotDownloaded)
        val query = SearchQuery()
        val presenter = SearchPresenter(FakeLibraryRepository(library), query, model)
        moleculeFlow(RecompositionMode.Immediate) { presenter.present(Channel<SharedEvents>().receiveAsFlow(), RecordingNavigator()) }.test {
            awaitItem()
            query.update(spoken, submitted = true, spoken = true)
            var state = awaitItem()
            while (state.results == null) state = awaitItem()
            assertEquals(spoken, library.searches.last())
            // The download finishes: the same description, through the model this time.
            model.status.value = ModelStatus.Downloaded
            while (state.results?.heading != "Best matches") state = awaitItem()
            assertEquals("The Martian", library.searches.last())
            cancelAndIgnoreRemainingEvents()
        }
    }

    @Test
    fun aPressedSearchShowsWhatItsDoingThenTheResults() = runTest {
        // The search waits for [answer], so the working view can be seen before the results.
        val answer = CompletableDeferred<ApiResult<List<MediaItem>>>()
        val library = object : LibraryApi by FakeLibraryApi() {
            override suspend fun search(query: String) = answer.await()
        }
        val query = SearchQuery()
        val presenter = SearchPresenter(FakeLibraryRepository(library), query, FakeLanguageModel())
        moleculeFlow(RecompositionMode.Immediate) { presenter.present(Channel<SharedEvents>().receiveAsFlow(), RecordingNavigator()) }.test {
            awaitItem()
            query.update("the martian", submitted = true)
            var state = awaitItem()
            while (state.working == null) state = awaitItem()
            assertEquals("Searching for “the martian”…", state.working)
            answer.complete(ApiResult.Content(listOf(martian)))
            while (state.results == null) state = awaitItem()
            assertEquals(null, state.working)
            assertEquals("Results for the martian", state.results!!.heading)
            cancelAndIgnoreRemainingEvents()
        }
    }

    @Test
    fun withoutTheModelTheWordsAreSearchedWhileItDownloads() = runTest {
        val library = FakeLibraryApi(search = ApiResult.Content(emptyList()))
        val model = FakeLanguageModel(reply = null)
        val query = SearchQuery()
        val presenter = SearchPresenter(FakeLibraryRepository(library), query, model)
        moleculeFlow(RecompositionMode.Immediate) { presenter.present(Channel<SharedEvents>().receiveAsFlow(), RecordingNavigator()) }.test {
            awaitItem()
            query.update(spoken, submitted = true, spoken = true)
            var state = awaitItem()
            while (state.results == null) state = awaitItem()
            assertEquals(spoken, library.searches.last())
            assertEquals(1, model.downloads)
            assertEquals("Nothing found for $spoken", state.results!!.nothingFound)
            cancelAndIgnoreRemainingEvents()
        }
    }
}
