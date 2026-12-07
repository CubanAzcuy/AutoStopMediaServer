package gives.robert.lgtv.feature.main.impl.main

import gives.robert.lgtv.testing.FakeDisplaySettingsStore
import gives.robert.lgtv.testing.FakeTrakt
import gives.robert.lgtv.testing.FakeWatchClock
import kotlin.time.Duration.Companion.minutes
import gives.robert.lgtv.feature.accounts.api.Accounts
import gives.robert.lgtv.feature.commonsense.api.CommonSenseLibrary
import gives.robert.lgtv.sdk.session.PrimaryAccountOwner
import gives.robert.lgtv.sdk.session.SubAccountSession
import gives.robert.lgtv.sdk.session.SubAccountLook
import gives.robert.lgtv.sdk.session.SubProfile
import app.cash.molecule.RecompositionMode
import app.cash.molecule.moleculeFlow
import app.cash.turbine.test
import gives.robert.lgtv.commonsense.api.SyncProgress
import gives.robert.lgtv.feature.movies.api.Movies
import gives.robert.lgtv.feature.search.api.Search
import gives.robert.lgtv.navigation.RecordingNavigator
import gives.robert.lgtv.navigation.RecordingNavigator.Call.GoTo
import gives.robert.lgtv.sdk.session.SearchQuery
import gives.robert.lgtv.sdk.session.SearchSubmission
import gives.robert.lgtv.testing.FakeCommonSenseSync
import gives.robert.lgtv.testing.TestSession
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Test

class MainPresenterTest {

    // updateInternal applies on Dispatchers.Main; unit tests have no Android main thread.
    @Before
    fun setMain() = Dispatchers.setMain(UnconfinedTestDispatcher())

    @After
    fun resetMain() = Dispatchers.resetMain()

    @Test
    fun searchOpensSearchThenClosingGoesBackToTheTabBefore() = runTest {
        val navigator = RecordingNavigator()
        val events = Channel<MainEvent>(Channel.UNLIMITED)
        backgroundScope.launch {
            moleculeFlow(RecompositionMode.Immediate) {
                MainPresenter(SearchQuery(), FakeCommonSenseSync(), TestSession, FakeWatchClock(), FakeDisplaySettingsStore(), FakeTrakt()).present(events.receiveAsFlow(), navigator)
            }.collect {}
        }

        events.send(MainEvent.TabShown(Movies))           // on Movies
        events.send(MainEvent.SearchActiveChanged(true))  // the field opens
        events.send(MainEvent.TabShown(Search))           // the shell shows Search
        events.send(MainEvent.SearchActiveChanged(false)) // the field closes
        runCurrent()

        assertEquals(listOf(GoTo(Search), GoTo(Movies)), navigator.calls)
    }

    @Test
    fun typingReachesTheSearchQuery() = runTest {
        val query = SearchQuery()
        val events = Channel<MainEvent>(Channel.UNLIMITED)
        backgroundScope.launch {
            moleculeFlow(RecompositionMode.Immediate) {
                MainPresenter(query, FakeCommonSenseSync(), TestSession, FakeWatchClock(), FakeDisplaySettingsStore(), FakeTrakt()).present(events.receiveAsFlow(), RecordingNavigator())
            }.collect {}
        }

        events.send(MainEvent.SearchChanged("dun"))
        events.send(MainEvent.SearchChanged("dune", submitted = true))
        runCurrent()

        assertEquals("dune", query.text.value)
        assertEquals(SearchSubmission("dune", spoken = false, number = 1), query.submitted.value)
    }

    @Test
    fun theGearOpensThePanelAndCommonSenseOpensItsPage() = runTest {
        val sync = FakeCommonSenseSync()
        val events = Channel<MainEvent>(Channel.UNLIMITED)
        val navigator = RecordingNavigator()
        // Made once, outside the composition: the state's callbacks belong to this instance.
        val presenter = MainPresenter(SearchQuery(), sync, TestSession, FakeWatchClock(), FakeDisplaySettingsStore(), FakeTrakt())
        moleculeFlow(RecompositionMode.Immediate) {
            presenter.present(events.receiveAsFlow(), navigator)
        }.test {
            events.send(MainEvent.SettingsShown(open = true))
            var state = awaitItem()
            while (state.settings == null) state = awaitItem()
            assertEquals(listOf("Switch account", "Parental controls", "Common Sense", "Trakt", "Loading board", "Component tests", "Attributions"), state.settings?.rows?.map { row -> row.label })

            sync.progress.value = SyncProgress.Running(rated = 84, total = 310)
            while (state.settings?.rows?.firstOrNull { row -> row.label == "Common Sense" }?.detail?.startsWith("Rating") != true) state = awaitItem()
            assertEquals("Rating in the background: 84 of 310 rated so far", state.settings?.rows?.firstOrNull { row -> row.label == "Common Sense" }?.detail)

            state.settings!!.rows.first { row -> row.label == "Common Sense" }.onClick()
            while (navigator.calls.isEmpty()) awaitItem()
            cancelAndIgnoreRemainingEvents()
        }
        assertEquals(listOf(RecordingNavigator.Call.Push(CommonSenseLibrary)), navigator.calls)
    }

    @Test
    fun aSubAccountGetsNoOwnerRowsAndBackGoesToTheAccounts() = runTest {
        val owner = TestSession as PrimaryAccountOwner
        val events = Channel<MainEvent>(Channel.UNLIMITED)
        val navigator = RecordingNavigator()
        val presenter = MainPresenter(SearchQuery(), FakeCommonSenseSync(), SubAccountSession(owner, SubProfile("sub-1", "Sam", maxAge = null, look = SubAccountLook.FULL)), FakeWatchClock(), FakeDisplaySettingsStore(), FakeTrakt())
        moleculeFlow(RecompositionMode.Immediate) {
            presenter.present(events.receiveAsFlow(), navigator)
        }.test {
            events.send(MainEvent.SettingsShown(open = true))
            var state = awaitItem()
            while (state.settings == null) state = awaitItem()
            assertEquals(listOf("Switch account", "Trakt", "Loading board", "Component tests", "Attributions"), state.settings?.rows?.map { row -> row.label })
            assertEquals("full mode: the full app", false, state.homeOnly)

            state.onLeave()
            while (navigator.calls.isEmpty()) awaitItem()
            cancelAndIgnoreRemainingEvents()
        }
        assertEquals(listOf(RecordingNavigator.Call.GoTo(Accounts, emptyList())), navigator.calls)
    }

    @Test
    fun aTimedAccountIsAskedBeforeLeavingAndLeavingEndsItsTime() = runTest {
        val owner = TestSession as PrimaryAccountOwner
        val clock = FakeWatchClock(left = 20.minutes)
        val navigator = RecordingNavigator()
        val timed = SubAccountSession(owner, SubProfile("sub-1", "Sam", maxAge = 8, look = SubAccountLook.GRID, timed = true, allowance = 30.minutes))
        val presenter = MainPresenter(SearchQuery(), FakeCommonSenseSync(), timed, clock, FakeDisplaySettingsStore(), FakeTrakt())
        moleculeFlow(RecompositionMode.Immediate) {
            presenter.present(Channel<MainEvent>().receiveAsFlow(), navigator)
        }.test {
            var state = awaitItem()
            state.onLeave()
            while (state.leaveConfirm == null) state = awaitItem()
            assertEquals("Leave Sam?", state.leaveConfirm?.title)
            state.leaveConfirm!!.onStay()
            while (state.leaveConfirm != null) state = awaitItem()
            assertEquals(emptyList<RecordingNavigator.Call>(), navigator.calls)

            state.onLeave()
            while (state.leaveConfirm == null) state = awaitItem()
            state.leaveConfirm!!.onLeave()
            while (navigator.calls.isEmpty()) awaitItem()
            cancelAndIgnoreRemainingEvents()
        }
        assertEquals(1, clock.ended.size)
        assertEquals(listOf(RecordingNavigator.Call.GoTo(Accounts, emptyList())), navigator.calls)
    }
}
