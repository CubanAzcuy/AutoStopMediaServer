package gives.robert.lgtv.feature.commonsense.impl

import androidx.compose.runtime.getValue
import gives.robert.lgtv.commonsense.api.CommonSenseSync
import gives.robert.lgtv.commonsense.api.PageLookup
import gives.robert.lgtv.commonsense.api.RatedTitle
import gives.robert.lgtv.commonsense.api.RatingState
import gives.robert.lgtv.navigation.RecordingNavigator
import gives.robert.lgtv.sdk.session.PrimaryAccountOwner
import gives.robert.lgtv.sdk.session.SubAccountSession
import gives.robert.lgtv.sdk.session.SubProfile
import gives.robert.lgtv.testing.FakeCommonSenseRatings
import gives.robert.lgtv.testing.FakeCommonSenseSync
import gives.robert.lgtv.testing.TestSession
import gives.robert.lgtv.testing.runPresenter
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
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
        val running = runPresenter(CommonSensePresenter(sync, ratings, TestSession), RecordingNavigator())
        assertEquals(listOf("Arrietty"), running.state.couldNotFind.map { it.title })
        assertEquals(listOf("Arrietty", "Heat"), running.state.allTitles.map { it.title })
        assertEquals(16, running.state.allTitles.last().age)

        running.send(CommonSenseEvent.SyncClicked)
        // Re-linking a rated one starts from its current review.
        running.send(CommonSenseEvent.TitleClicked("m1"))
        assertEquals("Common Sense says 16+", running.state.titleSheet?.summary)
        running.send(running.state.titleSheet!!.actions.first { it.label == "Change its review" }.onOk)
        assertEquals(heat.reviewUrl, running.state.linkSheet?.address)

        running.send(CommonSenseEvent.AddressChanged("not a review"))
        running.send(CommonSenseEvent.LookUpClicked)

        assertTrue(running.state.linkSheet?.notice != null)
        running.send(CommonSenseEvent.AddressChanged("https://www.commonsensemedia.org/movie-reviews/heat-1995"))
        running.send(CommonSenseEvent.LookUpClicked)
        assertEquals(1, sync.starts)
        assertEquals(mapOf("m1" to "https://www.commonsensemedia.org/movie-reviews/heat-1995"), sync.linked)
    }

    @Test
    fun anAgeOfYourOwnWinsAndCanBeUndone() = runTest {
        val ratings = FakeCommonSenseRatings().apply { titles.value = listOf(heat) }
        val running = runPresenter(CommonSensePresenter(FakeCommonSenseSync(), ratings, TestSession), RecordingNavigator())
        running.send(CommonSenseEvent.TitleClicked("m1"))
        running.send(running.state.titleSheet!!.actions.first { it.label == "Set the age yourself" }.onOk)
        running.send(CommonSenseEvent.AgePicked(13))
        assertTrue(running.state.allTitles.single().detail.contains("Set by you"))
        assertEquals(13, ratings.ownAges["m1"])

        running.send(CommonSenseEvent.TitleClicked("m1"))
        assertEquals("Set by you to 13+ (Common Sense says 16+)", running.state.titleSheet?.summary)
        running.send(running.state.titleSheet!!.actions.first { it.label == "Use Common Sense's age" }.onOk)
        assertEquals(null, ratings.ownAges["m1"])
    }

    @Test
    fun searchAndTheKindFilterNarrowTheListAndItsLetters() = runTest {
        val bluey = RatedTitle("s1", "Bluey", 2018, isShow = true, RatingState.Rated, age = 2, reviewUrl = null)
        val amelie = RatedTitle("m3", "Amélie", 2001, isShow = false, RatingState.NotLookedUp, age = null, reviewUrl = null)
        val ratings = FakeCommonSenseRatings().apply { titles.value = listOf(amelie, arrietty, bluey, heat) }
        val running = runPresenter(CommonSensePresenter(FakeCommonSenseSync(), ratings, TestSession), RecordingNavigator())
        assertEquals(2, running.state.letters.getValue('B').index)

        running.send(CommonSenseEvent.KindPicked(TitleKind.Shows))
        assertEquals(listOf("Bluey"), running.state.allTitles.map { it.title })

        running.send(CommonSenseEvent.KindPicked(TitleKind.All))
        running.send(CommonSenseEvent.QueryChanged("amelie"))
        assertEquals(listOf("Amélie"), running.state.allTitles.map { it.title })
    }

    @Test
    fun aPageThatCannotBeReadSaysWhy() = runTest {
        val lookup = MutableStateFlow<PageLookup>(PageLookup.Failed("an older one"))
        val sync = object : CommonSenseSync by FakeCommonSenseSync() {
            override fun pageLookup(itemId: String) = lookup
        }
        val ratings = FakeCommonSenseRatings().apply { titles.value = listOf(heat) }
        val running = runPresenter(CommonSensePresenter(sync, ratings, TestSession), RecordingNavigator())
        running.send(CommonSenseEvent.TitleClicked("m1"))
        running.send(CommonSenseEvent.LinkReviewClicked)
        running.send(CommonSenseEvent.AddressChanged("commonsensemedia.org/movie-reviews/heat"))
        running.send(CommonSenseEvent.LookUpClicked)
        assertTrue(running.state.notice.orEmpty().startsWith("Looking up Heat"))

        lookup.value = PageLookup.Reading
        runCurrent()
        lookup.value = PageLookup.Failed("that address isn't a Common Sense review page")
        runCurrent()
        assertEquals("Couldn't read that page: that address isn't a Common Sense review page", running.state.notice)
    }

    @Test
    fun aSubAccountChangesNothing() = runTest {
        val sync = FakeCommonSenseSync()
        val ratings = FakeCommonSenseRatings().apply { titles.value = listOf(heat) }
        val child = SubAccountSession(TestSession as PrimaryAccountOwner, SubProfile("sub-1", "Sam", maxAge = 8))
        val running = runPresenter(CommonSensePresenter(sync, ratings, child), RecordingNavigator())
        running.send(CommonSenseEvent.SyncClicked)
        running.send(CommonSenseEvent.TitleClicked("m1"))
        running.send(CommonSenseEvent.SetAgeClicked)
        running.send(CommonSenseEvent.AgePicked(3))
        running.send(CommonSenseEvent.TitleClicked("m1"))
        running.send(CommonSenseEvent.LinkReviewClicked)
        running.send(CommonSenseEvent.LookUpClicked)

        assertEquals(0, sync.starts)
        assertTrue(ratings.ownAges.isEmpty())
        assertTrue(sync.linked.isEmpty())
    }
}
