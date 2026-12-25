package gives.robert.lgtv.feature.serverselect.impl

import gives.robert.lgtv.feature.main.api.Main
import gives.robert.lgtv.feature.serveradd.api.ServerAdd
import gives.robert.lgtv.feature.serverselect.api.ServerSelect
import gives.robert.lgtv.feature.settings.api.Settings
import gives.robert.lgtv.navigation.RecordingNavigator
import gives.robert.lgtv.navigation.RecordingNavigator.Call.GoTo
import gives.robert.lgtv.navigation.RecordingNavigator.Call.Push
import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.sdk.session.CompleteSignIn
import gives.robert.lgtv.storage.api.SavedServer
import gives.robert.lgtv.storage.api.SavedUser
import gives.robert.lgtv.storage.api.StoredPin
import gives.robert.lgtv.testing.FakeAccountLockStore
import gives.robert.lgtv.testing.FakeServerStore
import gives.robert.lgtv.testing.FakeSignInManager
import gives.robert.lgtv.testing.runPresenter
import gives.robert.lgtv.ui.loading.DefaultLoadingPhrases
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

class ServerSelectPresenterTest {

    // Effects run on Dispatchers.Main; unit tests have no Android main thread.
    @Before
    fun setMain() = Dispatchers.setMain(UnconfinedTestDispatcher())

    @After
    fun resetMain() = Dispatchers.resetMain()

    private val den = SavedServer(
        baseUrl = "http://192.168.0.20:8096",
        kind = ServerKind.JELLYFIN,
        name = "Den",
        addedAtMillis = 0,
        lastUsedAtMillis = 0,
    )

    private val rob = SavedUser(den.baseUrl, "u1", "Rob", imageUrl = null, accessToken = "token-9", lastUsedAtMillis = 0)

    /** What the screen sees of them: no token. */
    private val denShown = DisplayServer(baseUrl = den.baseUrl, name = "Den", kind = ServerKind.JELLYFIN)

    private val signInManager = FakeSignInManager()

    private val locks = FakeAccountLockStore()

    private val store = FakeServerStore(listOf(den), users = listOf(rob))

    private fun presenter() = ServerSelectPresenter(
        store = store,
        completeSignIn = CompleteSignIn(store, signInManager),
        locks = locks,
        phrases = DefaultLoadingPhrases(),
    )

    @Test
    fun buttonsNavigate() = runTest {
        val navigator = RecordingNavigator()
        val running = runPresenter(presenter(), navigator)
        running.send(ServerSelectEvent.AddServerClicked)
        running.send(ServerSelectEvent.AddUserClicked(den.baseUrl))
        running.send(ServerSelectEvent.SettingsClicked)
        assertEquals(listOf(Push(ServerAdd()), Push(ServerAdd(den.baseUrl)), Push(Settings)), navigator.calls)
    }

    @Test
    fun aServerOpensItsUsersAndShowsNoMoreThanItDraws() = runTest {
        val running = runPresenter(presenter(), RecordingNavigator())
        assertEquals(SelectMediaLibPanel.SelectingServer(listOf(denShown)), running.state.panel)

        running.send(ServerSelectEvent.SelectServerClicked(den.baseUrl))
        val users = running.state.panel as SelectMediaLibPanel.SelectingUser
        assertEquals(denShown, users.selectedServer)
        // Only what the screen draws, with a fallback colour for the missing avatar.
        val shown = users.users.single()
        assertEquals("Rob", shown.userName)
        assertEquals(null, shown.imageUrl)
    }

    @Test
    fun deepLinkOpensOnThatServersUsers() = runTest {
        val running = runPresenter(presenter(), RecordingNavigator(), key = ServerSelect(den.baseUrl))
        assertEquals(denShown, (running.state.panel as SelectMediaLibPanel.SelectingUser).selectedServer)
    }

    @Test
    fun pickingAUserStartsTheirSessionAndOpensMain() = runTest {
        val navigator = RecordingNavigator()
        val running = runPresenter(presenter(), navigator, key = ServerSelect(den.baseUrl))
        // The screen hands back an id; the presenter finds the saved user (and token).
        running.send(ServerSelectEvent.SelectUserClicked(den.baseUrl, "u1"))
        assertEquals("token-9", signInManager.started.single().session.accessToken)
        assertEquals(listOf(GoTo(Main(), emptyList())), navigator.calls)
    }

    @Test
    fun aUserWithAPinIsNotSignedInFromHere() = runTest {
        locks.savePin(den.baseUrl, "u1", StoredPin("hash", "salt"))
        val navigator = RecordingNavigator()
        val running = runPresenter(presenter(), navigator, key = ServerSelect(den.baseUrl))
        running.send(ServerSelectEvent.SelectUserClicked(den.baseUrl, "u1"))
        assertTrue(signInManager.started.isEmpty())
        assertTrue(navigator.calls.isEmpty())
    }

    @Test
    fun backGoesFromUsersToServersThenLeaves() = runTest {
        val navigator = RecordingNavigator()
        val running = runPresenter(presenter(), navigator, key = ServerSelect(den.baseUrl))
        assertTrue(running.state.panel is SelectMediaLibPanel.SelectingUser)

        running.send(ServerSelectEvent.BackPressed)
        assertTrue(running.state.panel is SelectMediaLibPanel.SelectingServer)
        assertTrue(navigator.calls.isEmpty())

        running.send(ServerSelectEvent.BackPressed)
        assertEquals(listOf(RecordingNavigator.Call.Back), navigator.calls)
    }
}
