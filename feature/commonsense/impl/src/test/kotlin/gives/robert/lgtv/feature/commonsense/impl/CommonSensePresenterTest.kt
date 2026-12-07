package gives.robert.lgtv.feature.commonsense.impl

import app.cash.molecule.RecompositionMode
import app.cash.molecule.moleculeFlow
import app.cash.turbine.test
import gives.robert.lgtv.commonsense.api.RatedTitle
import gives.robert.lgtv.commonsense.api.RatingState
import gives.robert.lgtv.navigation.RecordingNavigator
import gives.robert.lgtv.testing.FakeCommonSenseRatings
import gives.robert.lgtv.testing.FakeCommonSenseSync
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

class CommonSensePresenterTest {
    private val heat = RatedTitle("m1", "Heat", 1995, isShow = false, RatingState.Rated, age = 16, reviewUrl = "https://www.commonsensemedia.org/movie-reviews/heat")
    private val arrietty = RatedTitle("m2", "Arrietty", 2010, isShow = false, RatingState.NotFound, age = null, reviewUrl = null)

    @Before
    fun setMain() = Dispatchers.setMain(UnconfinedTestDispatcher())

    @After
    fun resetMain() = Dispatchers.resetMain()

    @Test
    fun listsTheMissingThenEveryTitleAndLinksAnyByHand() = runTest {
        val sync = FakeCommonSenseSync()
        val ratings = FakeCommonSenseRatings().apply { titles.value = listOf(arrietty, heat) }
        val presenter = CommonSensePresenter(sync, ratings)
        moleculeFlow(RecompositionMode.Immediate) {
            presenter.present(Channel<CommonSenseEvent>().receiveAsFlow(), RecordingNavigator())
        }.test {
            var state = awaitItem()
            while (state.loading) state = awaitItem()
            assertEquals(listOf("Arrietty"), state.couldNotFind.map { it.title })
            assertEquals(listOf("Arrietty", "Heat"), state.allTitles.map { it.title })
            assertEquals(16, state.allTitles.last().age)

            state.sync.onClick()
            // Re-linking a rated one starts from its current review.
            state.allTitles.last().onClick()
            while (state.titleSheet == null) state = awaitItem()
            assertEquals("Common Sense says 16+", state.titleSheet?.summary)
            state.titleSheet!!.actions.first { it.label == "Change its review" }.onClick()
            while (state.linkSheet == null) state = awaitItem()
            assertEquals(heat.reviewUrl, state.linkSheet?.address)

            state.linkSheet!!.onAddressChange("not a review")
            while (state.linkSheet?.address != "not a review") state = awaitItem()
            state.linkSheet!!.onLookUp()
            while (state.linkSheet?.notice == null) state = awaitItem()

            state.linkSheet!!.onAddressChange("https://www.commonsensemedia.org/movie-reviews/heat-1995")
            while (state.linkSheet?.notice != null) state = awaitItem()
            state.linkSheet!!.onLookUp()
            while (state.linkSheet != null) state = awaitItem()
            cancelAndIgnoreRemainingEvents()
        }
        assertEquals(1, sync.starts)
        assertEquals(mapOf("m1" to "https://www.commonsensemedia.org/movie-reviews/heat-1995"), sync.linked)
    }

    @Test
    fun anAgeOfYourOwnWinsAndCanBeUndone() = runTest {
        val ratings = FakeCommonSenseRatings().apply { titles.value = listOf(heat) }
        val presenter = CommonSensePresenter(FakeCommonSenseSync(), ratings)
        moleculeFlow(RecompositionMode.Immediate) {
            presenter.present(Channel<CommonSenseEvent>().receiveAsFlow(), RecordingNavigator())
        }.test {
            var state = awaitItem()
            while (state.loading) state = awaitItem()
            state.allTitles.single().onClick()
            while (state.titleSheet == null) state = awaitItem()
            state.titleSheet!!.actions.first { it.label == "Set the age yourself" }.onClick()
            while (state.agePicker == null) state = awaitItem()
            state.agePicker!!.onPick(13)
            while (state.allTitles.single().detail.contains("Set by you").not()) state = awaitItem()
            assertEquals(13, ratings.ownAges["m1"])

            state.allTitles.single().onClick()
            while (state.titleSheet == null) state = awaitItem()
            assertEquals("Set by you to 13+ (Common Sense says 16+)", state.titleSheet?.summary)
            state.titleSheet!!.actions.first { it.label == "Use Common Sense's age" }.onClick()
            while (state.titleSheet != null) state = awaitItem()
            cancelAndIgnoreRemainingEvents()
        }
        assertEquals(null, ratings.ownAges["m1"])
    }

    @Test
    fun searchAndTheKindFilterNarrowTheListAndItsLetters() = runTest {
        val bluey = RatedTitle("s1", "Bluey", 2018, isShow = true, RatingState.Rated, age = 2, reviewUrl = null)
        val amelie = RatedTitle("m3", "Amélie", 2001, isShow = false, RatingState.NotLookedUp, age = null, reviewUrl = null)
        val ratings = FakeCommonSenseRatings().apply { titles.value = listOf(amelie, arrietty, bluey, heat) }
        val presenter = CommonSensePresenter(FakeCommonSenseSync(), ratings)
        moleculeFlow(RecompositionMode.Immediate) {
            presenter.present(Channel<CommonSenseEvent>().receiveAsFlow(), RecordingNavigator())
        }.test {
            var state = awaitItem()
            while (state.loading) state = awaitItem()
            assertEquals(2, state.letters.getValue('B').index)

            state.filters.first { it.label == "Shows" }.onClick()
            while (state.allTitles.size != 1) state = awaitItem()
            assertEquals(listOf("Bluey"), state.allTitles.map { it.title })

            state.filters.first { it.label == "All" }.onClick()
            state.onQueryChange("amelie")
            while (state.allTitles.map { it.title } != listOf("Amélie")) state = awaitItem()
            cancelAndIgnoreRemainingEvents()
        }
    }
}
