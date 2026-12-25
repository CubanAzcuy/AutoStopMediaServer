package gives.robert.lgtv.feature.main.impl.main

import androidx.compose.ui.semantics.selected
import gives.robert.lgtv.commonsense.api.SyncProgress
import gives.robert.lgtv.feature.accounts.api.Accounts
import gives.robert.lgtv.feature.commonsense.api.CommonSenseLibrary
import gives.robert.lgtv.feature.main.api.Main
import gives.robert.lgtv.feature.main.api.MainTab
import gives.robert.lgtv.feature.movies.api.Movies
import gives.robert.lgtv.feature.search.api.Search
import gives.robert.lgtv.navigation.RecordingNavigator
import gives.robert.lgtv.navigation.RecordingNavigator.Call.GoTo
import gives.robert.lgtv.sdk.session.PrimaryAccountOwner
import gives.robert.lgtv.sdk.session.SearchQuery
import gives.robert.lgtv.sdk.session.SearchSubmission
import gives.robert.lgtv.sdk.session.SubAccountLook
import gives.robert.lgtv.sdk.session.SubAccountSession
import gives.robert.lgtv.sdk.session.SubProfile
import gives.robert.lgtv.storage.api.AccountKey
import gives.robert.lgtv.testing.FakeCommonSenseSync
import gives.robert.lgtv.testing.FakeDisplaySettingsStore
import gives.robert.lgtv.testing.FakeTrakt
import gives.robert.lgtv.testing.FakeWatchClock
import gives.robert.lgtv.testing.TestSession
import gives.robert.lgtv.testing.runPresenter
import gives.robert.lgtv.trakt.api.TraktLink
import kotlin.time.Duration.Companion.minutes
import kotlinx.coroutines.Dispatchers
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

    // Effects run on Dispatchers.Main; unit tests have no Android main thread.
    @Before
    fun setMain() = Dispatchers.setMain(UnconfinedTestDispatcher())

    @After
    fun resetMain() = Dispatchers.resetMain()

    @Test
    fun searchOpensSearchThenClosingGoesBackToTheTabBefore() = runTest {
        val navigator = RecordingNavigator()
        val presenter = MainPresenter(SearchQuery(), FakeCommonSenseSync(), TestSession, FakeWatchClock(), FakeDisplaySettingsStore(), FakeTrakt())
        val running = runPresenter(presenter, navigator)
        running.send(MainEvent.TabShown(Movies))           // on Movies
        running.send(MainEvent.SearchActiveChanged(true))  // the field opens
        running.send(MainEvent.TabShown(Search))           // the shell shows Search
        running.send(MainEvent.SearchActiveChanged(false)) // the field closes

        assertEquals(listOf(GoTo(Search), GoTo(Movies)), navigator.calls)
    }

    @Test
    fun typingReachesTheSearchQuery() = runTest {
        val query = SearchQuery()
        val presenter = MainPresenter(query, FakeCommonSenseSync(), TestSession, FakeWatchClock(), FakeDisplaySettingsStore(), FakeTrakt())
        val running = runPresenter(presenter, RecordingNavigator())
        running.send(MainEvent.SearchChanged("dun"))
        running.send(MainEvent.SearchChanged("dune", submitted = true))

        assertEquals("dune", query.text.value)
        assertEquals(SearchSubmission("dune", spoken = false, number = 1), query.submitted.value)
    }

    @Test
    fun theGearOpensThePanelAndCommonSenseOpensItsPage() = runTest {
        val sync = FakeCommonSenseSync()
        val navigator = RecordingNavigator()
        // Made once, outside the composition: the state's callbacks belong to this instance.
        val running = runPresenter(MainPresenter(SearchQuery(), sync, TestSession, FakeWatchClock(), FakeDisplaySettingsStore(), FakeTrakt()), navigator)
        running.send(MainEvent.SettingsShown(open = true))
        assertEquals(listOf("Switch account", "Parental controls", "Common Sense", "Trakt", "Loading board", "Component tests", "Attributions"), running.state.settings?.map { row -> row.label })

        sync.progress.value = SyncProgress.Running(rated = 84, total = 310)
        runCurrent()
        assertEquals("Rating in the background: 84 of 310 rated so far", running.state.settings?.firstOrNull { row -> row.label == "Common Sense" }?.detail)

        running.send(MainEvent.SettingPicked(SettingsAction.CommonSense))
        assertEquals(listOf(RecordingNavigator.Call.Push(CommonSenseLibrary)), navigator.calls)
    }

    @Test
    fun aSubAccountGetsNoOwnerRowsAndBackGoesToTheAccounts() = runTest {
        val owner = TestSession as PrimaryAccountOwner
        val navigator = RecordingNavigator()
        val running = runPresenter(MainPresenter(SearchQuery(), FakeCommonSenseSync(), SubAccountSession(owner, SubProfile("sub-1", "Sam", maxAge = null, look = SubAccountLook.FULL)), FakeWatchClock(), FakeDisplaySettingsStore(), FakeTrakt()), navigator)
        running.send(MainEvent.SettingsShown(open = true))
        assertEquals(listOf("Switch account", "Loading board", "Component tests", "Attributions"), running.state.settings?.map { row -> row.label })
        assertEquals("full mode: the full app", false, running.state.homeOnly)

        running.send(MainEvent.Left)
        assertEquals(listOf(RecordingNavigator.Call.GoTo(Accounts, emptyList())), navigator.calls)
    }

    @Test
    fun unlinkingTraktAsksFirst() = runTest {
        val account = AccountKey(TestSession.baseUrl, TestSession.accountId)
        val trakt = FakeTrakt().apply { links.value = mapOf(account to TraktLink.Linked("rob")) }
        val presenter = MainPresenter(SearchQuery(), FakeCommonSenseSync(), TestSession, FakeWatchClock(), FakeDisplaySettingsStore(), trakt)
        val running = runPresenter(presenter, RecordingNavigator())
        running.send(MainEvent.SettingPicked(SettingsAction.Trakt))
        assertEquals("Unlink Trakt?", running.state.unlinkConfirm?.title)
        running.send(MainEvent.UnlinkAnswered(unlink = false))
        assertEquals(null, running.state.unlinkConfirm)
        assertEquals(emptyList<AccountKey>(), trakt.unlinked)

        running.send(MainEvent.SettingPicked(SettingsAction.Trakt))
        running.send(MainEvent.UnlinkAnswered(unlink = true))
        assertEquals(listOf(account), trakt.unlinked)
    }

    @Test
    fun aSubAccountCannotUnlinkTrakt() = runTest {
        val child = SubAccountSession(TestSession as PrimaryAccountOwner, SubProfile("sub-1", "Sam", maxAge = null, look = SubAccountLook.FULL))
        val account = AccountKey(child.baseUrl, child.accountId)
        val trakt = FakeTrakt().apply { links.value = mapOf(account to TraktLink.Linked("sam")) }
        val presenter = MainPresenter(SearchQuery(), FakeCommonSenseSync(), child, FakeWatchClock(), FakeDisplaySettingsStore(), trakt)
        val running = runPresenter(presenter, RecordingNavigator())
        running.send(MainEvent.SettingPicked(SettingsAction.Trakt))
        assertEquals(null, running.state.unlinkConfirm)
        running.send(MainEvent.UnlinkAnswered(unlink = true))
        assertEquals(emptyList<AccountKey>(), trakt.unlinked)
    }

    @Test
    fun aTimedAccountIsAskedBeforeLeavingAndLeavingEndsItsTime() = runTest {
        val owner = TestSession as PrimaryAccountOwner
        val clock = FakeWatchClock(left = 20.minutes)
        val navigator = RecordingNavigator()
        val timed = SubAccountSession(owner, SubProfile("sub-1", "Sam", maxAge = 8, look = SubAccountLook.GRID, timed = true, allowance = 30.minutes))
        val running = runPresenter(MainPresenter(SearchQuery(), FakeCommonSenseSync(), timed, clock, FakeDisplaySettingsStore(), FakeTrakt()), navigator)
        running.send(MainEvent.Left)
        assertEquals("Leave Sam?", running.state.leaveConfirm?.title)
        running.send(MainEvent.LeaveAnswered(leave = false))
        assertEquals(null, running.state.leaveConfirm)
        assertEquals(emptyList<RecordingNavigator.Call>(), navigator.calls)

        running.send(MainEvent.Left)
        running.send(MainEvent.LeaveAnswered(leave = true))
        assertEquals(1, clock.ended.size)
        assertEquals(listOf(RecordingNavigator.Call.GoTo(Accounts, emptyList())), navigator.calls)
    }

    @Test
    fun theFirstFrameAlreadyHasTheTabItOpenedOn() = runTest {
        val presenter = MainPresenter(SearchQuery(), FakeCommonSenseSync(), TestSession, FakeWatchClock(), FakeDisplaySettingsStore(), FakeTrakt())
        assertEquals(Movies, runPresenter(presenter, RecordingNavigator(), key = Main(MainTab.Movies)).state.selected)
    }
}
