package gives.robert.lgtv.feature.serveradd.impl

import app.cash.molecule.RecompositionMode
import app.cash.molecule.moleculeFlow
import app.cash.turbine.ReceiveTurbine
import app.cash.turbine.test
import gives.robert.lgtv.feature.main.api.Main
import gives.robert.lgtv.feature.serveradd.api.ServerAdd
import gives.robert.lgtv.feature.serverselect.api.ServerSelect
import gives.robert.lgtv.feature.settings.api.Settings
import gives.robert.lgtv.navigation.RecordingNavigator
import gives.robert.lgtv.navigation.RecordingNavigator.Call.Back
import gives.robert.lgtv.navigation.RecordingNavigator.Call.GoTo
import gives.robert.lgtv.navigation.RecordingNavigator.Call.Push
import gives.robert.lgtv.sdk.api.ApiError
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.server.DiscoveredServer
import gives.robert.lgtv.sdk.api.server.ServerInfo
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
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import kotlin.time.Duration
import kotlin.time.Duration.Companion.seconds

class ServerAddPresenterTest {

    // updateInternal applies on Dispatchers.Main; unit tests have no Android main thread.
    @Before
    fun setMain() = Dispatchers.setMain(UnconfinedTestDispatcher())

    @After
    fun resetMain() = Dispatchers.resetMain()

    private val den = DiscoveredServer(id = "den", name = "Den", address = "http://192.168.0.20:8096")

    private fun presenter(
        server: FakeJellyfin,
        store: ServerStore = FakeStore(),
        signInManager: SignInManager = FakeSignInManager(),
        pollInterval: Duration = Duration.ZERO,
    ) = ServerAddPresenter(
        apis = FakeApis(server),
        phrases = DefaultLoadingPhrases(),
        store = store,
        signInManager = signInManager,
        pollInterval = pollInterval,
    )

    private suspend fun ReceiveTurbine<ServerAddState>.awaitUntil(predicate: (ServerAddState) -> Boolean): ServerAddState {
        var state = awaitItem()
        while (!predicate(state)) state = awaitItem()
        return state
    }

    @Test
    fun jellyfinFindsServersThenSignsInAndSaves() = runTest {
        val store = FakeStore()
        val signInManager = FakeSignInManager()
        val navigator = RecordingNavigator()
        val events = Channel<ServerAddEvent>(Channel.UNLIMITED)
        val presenter = presenter(FakeJellyfin(approvedAfterPolls = 2, found = listOf(den)), store, signInManager)

        moleculeFlow(RecompositionMode.Immediate) { presenter.present(events.receiveAsFlow(), navigator) }.test {
            assertEquals(ServerAddPanel.ChooseType, awaitItem().panel)

            events.send(ServerAddEvent.TypePicked(ServerKind.JELLYFIN))
            val found = awaitUntil { it.panel is ServerAddPanel.ServersFound }.panel as ServerAddPanel.ServersFound
            assertEquals(listOf(den), found.servers)

            events.send(ServerAddEvent.ServerPicked(den))
            val code = awaitUntil { it.panel is ServerAddPanel.SignInCode }.panel as ServerAddPanel.SignInCode
            assertEquals("ABC123".toList(), code.code)

            // Approved: saved, the session started, then Main with this server's users behind it.
            testScheduler.advanceUntilIdle()
            assertEquals(listOf(den.address), store.saved)
            assertEquals("token-1", signInManager.started.single().session.accessToken)
            assertEquals(listOf(GoTo(Main(), emptyList())), navigator.calls)
            cancelAndIgnoreRemainingEvents()
        }
    }

    @Test
    fun nothingFoundGoesToTheAddressField() = runTest {
        val events = Channel<ServerAddEvent>(Channel.UNLIMITED)
        val presenter = presenter(FakeJellyfin(found = emptyList()))

        moleculeFlow(RecompositionMode.Immediate) { presenter.present(events.receiveAsFlow(), RecordingNavigator()) }.test {
            awaitItem()
            events.send(ServerAddEvent.TypePicked(ServerKind.JELLYFIN))
            val panel = awaitUntil { it.panel is ServerAddPanel.EnterAddress }.panel as ServerAddPanel.EnterAddress
            assertEquals(ServerKind.JELLYFIN, panel.kind)
            cancelAndIgnoreRemainingEvents()
        }
    }

    @Test
    fun aFailedConnectShowsTheReasonOnTheAddress() = runTest {
        val events = Channel<ServerAddEvent>(Channel.UNLIMITED)
        val presenter = presenter(FakeJellyfin(connectError = ApiError.Unreachable("http://nope")))

        moleculeFlow(RecompositionMode.Immediate) { presenter.present(events.receiveAsFlow(), RecordingNavigator()) }.test {
            awaitItem()
            events.send(ServerAddEvent.TypePicked(ServerKind.PLEX))
            awaitUntil { it.panel is ServerAddPanel.EnterAddress }
            events.send(ServerAddEvent.AddressChanged("http://nope"))
            events.send(ServerAddEvent.ConnectClicked)
            val panel = awaitUntil { (it.panel as? ServerAddPanel.EnterAddress)?.error != null }.panel as ServerAddPanel.EnterAddress
            assertEquals("Couldn't reach http://nope", panel.error)
            assertEquals("http://nope", panel.address)
            cancelAndIgnoreRemainingEvents()
        }
    }

    @Test
    fun backStepsThroughPanelsThenLeaves() = runTest {
        val navigator = RecordingNavigator()
        val events = Channel<ServerAddEvent>(Channel.UNLIMITED)
        val presenter = presenter(FakeJellyfin())

        moleculeFlow(RecompositionMode.Immediate) { presenter.present(events.receiveAsFlow(), navigator) }.test {
            awaitItem()
            events.send(ServerAddEvent.TypePicked(ServerKind.PLEX))
            awaitUntil { it.panel is ServerAddPanel.EnterAddress }
            events.send(ServerAddEvent.BackPressed)
            awaitUntil { it.panel == ServerAddPanel.ChooseType }
            assertTrue(navigator.calls.isEmpty())

            events.send(ServerAddEvent.SettingsClicked)
            events.send(ServerAddEvent.BackPressed)
            expectNoEvents()
            assertEquals(listOf(Push(Settings), Back), navigator.calls)
            cancelAndIgnoreRemainingEvents()
        }
    }

    @Test
    fun deepLinkAddsAUserToASavedServerAndBackLeaves() = runTest {
        val navigator = RecordingNavigator()
        val events = Channel<ServerAddEvent>(Channel.UNLIMITED)
        val saved = SavedServer(den.address, ServerKind.JELLYFIN, den.name, addedAtMillis = 0, lastUsedAtMillis = 0)
        // Polls a second apart (virtual time), so the code is still waiting when Back is pressed.
        val presenter = presenter(FakeJellyfin(), FakeStore(known = listOf(saved)), pollInterval = 1.seconds)
        presenter.navKey = ServerAdd(baseUrl = den.address)

        moleculeFlow(RecompositionMode.Immediate) { presenter.present(events.receiveAsFlow(), navigator) }.test {
            // Straight to that server's code: no type picker, no search.
            val code = awaitUntil { it.panel is ServerAddPanel.SignInCode }.panel as ServerAddPanel.SignInCode
            assertEquals("ABC123".toList(), code.code)

            events.send(ServerAddEvent.BackPressed)
            testScheduler.advanceUntilIdle()
            assertEquals(listOf(Back), navigator.calls)
            cancelAndIgnoreRemainingEvents()
        }
    }

    @Test
    fun hoveringTypeSetsBackground() = runTest {
        val events = Channel<ServerAddEvent>(Channel.UNLIMITED)
        val presenter = presenter(FakeJellyfin())
        moleculeFlow(RecompositionMode.Immediate) { presenter.present(events.receiveAsFlow(), RecordingNavigator()) }.test {
            assertEquals(ServerKind.JELLYFIN, awaitItem().background)
            events.send(ServerAddEvent.TypeHovered(ServerKind.PLEX))
            assertEquals(ServerKind.PLEX, awaitItem().background)
            cancelAndIgnoreRemainingEvents()
        }
    }
}

/** Records which servers were saved; [known] are the servers already saved. */
private class FakeStore(private val known: List<SavedServer> = emptyList()) : ServerStore {
    val saved = mutableListOf<String>()
    override suspend fun saveServer(baseUrl: String, kind: ServerKind, name: String) { saved += baseUrl }
    override suspend fun saveUser(baseUrl: String, userId: String, userName: String, imageUrl: String?, accessToken: String) = Unit
    override fun observeServers(): Flow<List<SavedServer>> = emptyFlow()
    override suspend fun servers(): List<SavedServer> = emptyList()
    override suspend fun server(baseUrl: String): SavedServer? = known.firstOrNull { it.baseUrl == baseUrl }
    override suspend fun hasServers(): Boolean = saved.isNotEmpty()
    override suspend fun removeServer(baseUrl: String) = Unit
    override fun observeUsers(baseUrl: String): Flow<List<SavedUser>> = emptyFlow()
    override suspend fun users(baseUrl: String): List<SavedUser> = emptyList()
    override suspend fun touchUser(baseUrl: String, userId: String) = Unit
    override suspend fun removeUser(baseUrl: String, userId: String) = Unit
    override suspend fun lastSession(): SavedSession? = null
}

