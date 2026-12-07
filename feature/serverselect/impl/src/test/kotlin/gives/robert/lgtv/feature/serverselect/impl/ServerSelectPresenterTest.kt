package gives.robert.lgtv.feature.serverselect.impl

import app.cash.molecule.RecompositionMode
import app.cash.molecule.moleculeFlow
import gives.robert.lgtv.feature.main.api.Main
import gives.robert.lgtv.feature.serveradd.api.ServerAdd
import gives.robert.lgtv.feature.serverselect.api.ServerSelect
import gives.robert.lgtv.feature.settings.api.Settings
import gives.robert.lgtv.navigation.RecordingNavigator
import gives.robert.lgtv.navigation.RecordingNavigator.Call.GoTo
import gives.robert.lgtv.navigation.RecordingNavigator.Call.Push
import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.sdk.session.AccountSession
import gives.robert.lgtv.sdk.session.SessionGraph
import gives.robert.lgtv.sdk.session.SignInManager
import gives.robert.lgtv.storage.api.SavedServer
import gives.robert.lgtv.storage.api.SavedSession
import gives.robert.lgtv.storage.api.SavedUser
import gives.robert.lgtv.storage.api.ServerStore
import gives.robert.lgtv.testing.FakeSignInManager
import gives.robert.lgtv.ui.loading.DefaultLoadingPhrases
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.emptyFlow
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.launch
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

class ServerSelectPresenterTest {

    // updateInternal applies on Dispatchers.Main; unit tests have no Android main thread.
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

    private fun presenter() = ServerSelectPresenter(
        store = FakeStore(listOf(den), users = listOf(rob)),
        signInManager = signInManager,
        phrases = DefaultLoadingPhrases(),
    )

    @Test
    fun buttonsNavigate() = runTest {
        val navigator = RecordingNavigator()
        val events = Channel<ServerSelectEvent>(Channel.UNLIMITED)
        backgroundScope.launch {
            moleculeFlow(RecompositionMode.Immediate) {
                presenter().present(events.receiveAsFlow(), navigator)
            }.collect {}
        }

        events.send(ServerSelectEvent.AddServerClicked)
        events.send(ServerSelectEvent.AddUserClicked(den.baseUrl))
        events.send(ServerSelectEvent.SettingsClicked)
        runCurrent()

        assertEquals(listOf(Push(ServerAdd()), Push(ServerAdd(den.baseUrl)), Push(Settings)), navigator.calls)
    }

    @Test
    fun panelCallbacksGoThroughOnEvent() = runTest {
        val navigator = RecordingNavigator()
        val presenter = presenter()
        var latest: ServerSelectState? = null
        backgroundScope.launch {
            moleculeFlow(RecompositionMode.Immediate) {
                presenter.present(Channel<ServerSelectEvent>().receiveAsFlow(), navigator)
            }.collect { latest = it }
        }
        runCurrent()

        val servers = latest?.panel as SelectMediaLibPanel.SelectingServer
        assertEquals(listOf(denShown), servers.servers)
        servers.onAddServerClick()
        servers.onSelectServerClick(denShown)
        runCurrent()

        assertEquals(listOf(Push(ServerAdd())), navigator.calls)
        val users = latest?.panel as SelectMediaLibPanel.SelectingUser
        assertEquals(denShown, users.selectedServer)
        // Only what the screen draws, with a fallback colour for the missing avatar.
        val shown = users.users.single()
        assertEquals("Rob", shown.userName)
        assertEquals(null, shown.imageUrl)
    }

    @Test
    fun deepLinkOpensOnThatServersUsers() = runTest {
        val presenter = presenter().apply { navKey = ServerSelect(den.baseUrl) }
        var latest: ServerSelectState? = null
        backgroundScope.launch {
            moleculeFlow(RecompositionMode.Immediate) {
                presenter.present(Channel<ServerSelectEvent>().receiveAsFlow(), RecordingNavigator())
            }.collect { latest = it }
        }
        runCurrent()

        assertEquals(denShown, (latest?.panel as SelectMediaLibPanel.SelectingUser).selectedServer)
    }

    @Test
    fun pickingAUserStartsTheirSessionAndOpensMain() = runTest {
        val navigator = RecordingNavigator()
        val presenter = presenter().apply { navKey = ServerSelect(den.baseUrl) }
        var latest: ServerSelectState? = null
        backgroundScope.launch {
            moleculeFlow(RecompositionMode.Immediate) {
                presenter.present(Channel<ServerSelectEvent>().receiveAsFlow(), navigator)
            }.collect { latest = it }
        }
        runCurrent()
        val panel = latest?.panel as SelectMediaLibPanel.SelectingUser

        // The screen hands back what it was shown; the presenter finds the saved user (and token).
        panel.onSelectUserClick(panel.selectedServer, panel.users.single())
        runCurrent()

        assertEquals("token-9", signInManager.started.single().session.accessToken)
        assertEquals(listOf(GoTo(Main(), emptyList())), navigator.calls)
    }

    @Test
    fun backGoesFromUsersToServersThenLeaves() = runTest {
        val navigator = RecordingNavigator()
        val events = Channel<ServerSelectEvent>(Channel.UNLIMITED)
        val presenter = presenter().apply { navKey = ServerSelect(den.baseUrl) }
        var latest: ServerSelectState? = null
        backgroundScope.launch {
            moleculeFlow(RecompositionMode.Immediate) { presenter.present(events.receiveAsFlow(), navigator) }.collect { latest = it }
        }
        runCurrent()
        assertTrue(latest?.panel is SelectMediaLibPanel.SelectingUser)

        (latest?.panel as SelectMediaLibPanel.SelectingUser).onSwitchServerClick()
        runCurrent()
        assertTrue(latest?.panel is SelectMediaLibPanel.SelectingServer)
        assertTrue(navigator.calls.isEmpty())

        events.send(ServerSelectEvent.BackPressed)
        runCurrent()
        assertEquals(listOf(RecordingNavigator.Call.Back), navigator.calls)
    }
}

/** Returns [servers] and [users]; the rest of the store isn't used here. */
private class FakeStore(private val servers: List<SavedServer>, private val users: List<SavedUser> = emptyList()) : ServerStore {
    override fun observeServers(): Flow<List<SavedServer>> = emptyFlow()
    override suspend fun servers(): List<SavedServer> = servers
    override suspend fun server(baseUrl: String): SavedServer? = servers.firstOrNull { it.baseUrl == baseUrl }
    override suspend fun hasServers(): Boolean = servers.isNotEmpty()
    override suspend fun saveServer(baseUrl: String, kind: ServerKind, name: String) = Unit
    override suspend fun removeServer(baseUrl: String) = Unit
    override fun observeUsers(baseUrl: String): Flow<List<SavedUser>> = emptyFlow()
    override suspend fun users(baseUrl: String): List<SavedUser> = users.filter { it.baseUrl == baseUrl }
    override suspend fun saveUser(baseUrl: String, userId: String, userName: String, imageUrl: String?, accessToken: String) = Unit
    override suspend fun touchUser(baseUrl: String, userId: String) = Unit
    override suspend fun removeUser(baseUrl: String, userId: String) = Unit
    override suspend fun lastSession(): SavedSession? = null
}

