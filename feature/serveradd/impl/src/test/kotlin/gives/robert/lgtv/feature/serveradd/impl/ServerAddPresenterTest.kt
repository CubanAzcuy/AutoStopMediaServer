package gives.robert.lgtv.feature.serveradd.impl

import androidx.compose.foundation.background
import app.cash.turbine.ReceiveTurbine
import app.cash.turbine.test
import gives.robert.lgtv.feature.main.api.Main
import gives.robert.lgtv.feature.serveradd.api.ServerAdd
import gives.robert.lgtv.feature.settings.api.Settings
import gives.robert.lgtv.navigation.RecordingNavigator
import gives.robert.lgtv.navigation.RecordingNavigator.Call.Back
import gives.robert.lgtv.navigation.RecordingNavigator.Call.GoTo
import gives.robert.lgtv.navigation.RecordingNavigator.Call.Push
import gives.robert.lgtv.sdk.api.ApiError
import gives.robert.lgtv.sdk.api.server.DiscoveredServer
import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.sdk.session.CompleteSignIn
import gives.robert.lgtv.sdk.session.SignInManager
import gives.robert.lgtv.storage.api.SavedServer
import gives.robert.lgtv.storage.api.SavedSession
import gives.robert.lgtv.storage.api.SavedUser
import gives.robert.lgtv.storage.api.ServerStore
import gives.robert.lgtv.testing.FakeSignInManager
import gives.robert.lgtv.testing.LatestSink
import gives.robert.lgtv.testing.presenterFlow
import gives.robert.lgtv.testing.states
import gives.robert.lgtv.ui.loading.DefaultLoadingPhrases
import kotlin.time.Duration
import kotlin.time.Duration.Companion.seconds
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.emptyFlow
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

class ServerAddPresenterTest {

    // Effects run on Dispatchers.Main; unit tests have no Android main thread.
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
        store = store,
        steps = SignInSteps(FakeApis(server), DefaultLoadingPhrases(), CompleteSignIn(store, signInManager), pollInterval),
    )

    private suspend fun ReceiveTurbine<ServerAddState>.awaitUntil(predicate: (ServerAddState) -> Boolean): ServerAddState {
        var state = awaitItem()
        while (!predicate(state)) state = awaitItem()
        return state
    }

    @Test
    fun jellyfinFindsServersThenSignsInAndSaves() = runTest {
        val events = LatestSink<ServerAddEvent>()
        val store = FakeStore()
        val signInManager = FakeSignInManager()
        val navigator = RecordingNavigator()
        val presenter = presenter(FakeJellyfin(approvedAfterPolls = 2, found = listOf(den)), store, signInManager)

        presenterFlow(presenter, navigator).states(events).test {
            assertEquals(ServerAddPanel.ChooseType, awaitItem().panel)

            events(ServerAddEvent.TypePicked(ServerKind.JELLYFIN))
            val found = awaitUntil { it.panel is ServerAddPanel.ServersFound }.panel as ServerAddPanel.ServersFound
            assertEquals(listOf(den), found.servers)

            events(ServerAddEvent.ServerPicked(den))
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
        val events = LatestSink<ServerAddEvent>()
        val presenter = presenter(FakeJellyfin(found = emptyList()))

        presenterFlow(presenter, RecordingNavigator()).states(events).test {
            awaitItem()
            events(ServerAddEvent.TypePicked(ServerKind.JELLYFIN))
            val panel = awaitUntil { it.panel is ServerAddPanel.EnterAddress }.panel as ServerAddPanel.EnterAddress
            assertEquals(ServerKind.JELLYFIN, panel.kind)
            cancelAndIgnoreRemainingEvents()
        }
    }

    @Test
    fun aFailedConnectShowsTheReasonOnTheAddress() = runTest {
        val events = LatestSink<ServerAddEvent>()
        val presenter = presenter(FakeJellyfin(connectError = ApiError.Unreachable("http://nope")))

        presenterFlow(presenter, RecordingNavigator()).states(events).test {
            awaitItem()
            events(ServerAddEvent.TypePicked(ServerKind.PLEX))
            awaitUntil { it.panel is ServerAddPanel.EnterAddress }
            events(ServerAddEvent.AddressChanged("http://nope"))
            events(ServerAddEvent.ConnectClicked)
            val panel = awaitUntil { (it.panel as? ServerAddPanel.EnterAddress)?.error != null }.panel as ServerAddPanel.EnterAddress
            assertEquals("Couldn't reach http://nope", panel.error)
            assertEquals("http://nope", panel.address)
            cancelAndIgnoreRemainingEvents()
        }
    }

    @Test
    fun backStepsThroughPanelsThenLeaves() = runTest {
        val events = LatestSink<ServerAddEvent>()
        val navigator = RecordingNavigator()
        val presenter = presenter(FakeJellyfin())

        presenterFlow(presenter, navigator).states(events).test {
            awaitItem()
            events(ServerAddEvent.TypePicked(ServerKind.PLEX))
            awaitUntil { it.panel is ServerAddPanel.EnterAddress }
            events(ServerAddEvent.BackPressed)
            awaitUntil { it.panel == ServerAddPanel.ChooseType }
            assertTrue(navigator.calls.isEmpty())

            events(ServerAddEvent.SettingsClicked)
            events(ServerAddEvent.BackPressed)
            expectNoEvents()
            assertEquals(listOf(Push(Settings), Back), navigator.calls)
            cancelAndIgnoreRemainingEvents()
        }
    }

    @Test
    fun deepLinkAddsAUserToASavedServerAndBackLeaves() = runTest {
        val events = LatestSink<ServerAddEvent>()
        val navigator = RecordingNavigator()
        val saved = SavedServer(den.address, ServerKind.JELLYFIN, den.name, addedAtMillis = 0, lastUsedAtMillis = 0)
        // Polls a second apart (virtual time), so the code is still waiting when Back is pressed.
        val presenter = presenter(FakeJellyfin(), FakeStore(known = listOf(saved)), pollInterval = 1.seconds)

        presenterFlow(presenter, navigator, key = ServerAdd(baseUrl = den.address)).states(events).test {
            // Straight to that server's code: no type picker, no search.
            val code = awaitUntil { it.panel is ServerAddPanel.SignInCode }.panel as ServerAddPanel.SignInCode
            assertEquals("ABC123".toList(), code.code)

            events(ServerAddEvent.BackPressed)
            testScheduler.advanceUntilIdle()
            assertEquals(listOf(Back), navigator.calls)
            cancelAndIgnoreRemainingEvents()
        }
    }

    @Test
    fun hoveringTypeSetsBackground() = runTest {
        val events = LatestSink<ServerAddEvent>()
        val presenter = presenter(FakeJellyfin())
        presenterFlow(presenter, RecordingNavigator()).states(events).test {
            assertEquals(ServerKind.JELLYFIN, awaitItem().background)
            events(ServerAddEvent.TypeHovered(ServerKind.PLEX))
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

