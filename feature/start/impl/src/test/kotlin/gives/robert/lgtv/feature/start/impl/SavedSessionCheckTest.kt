package gives.robert.lgtv.feature.start.impl

import gives.robert.lgtv.feature.start.api.StartDestination
import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.sdk.session.AccountSession
import gives.robert.lgtv.sdk.session.SessionGraph
import gives.robert.lgtv.sdk.session.SignInManager
import gives.robert.lgtv.storage.api.SavedServer
import gives.robert.lgtv.storage.api.SavedSession
import gives.robert.lgtv.storage.api.SavedUser
import gives.robert.lgtv.storage.api.ServerStore
import gives.robert.lgtv.testing.FakeSignInManager
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.emptyFlow
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class SavedSessionCheckTest {

    private val den = SavedServer("http://den", ServerKind.JELLYFIN, "Den", addedAtMillis = 0, lastUsedAtMillis = 0)
    private val rob = SavedUser("http://den", "u1", "Rob", imageUrl = null, accessToken = "token-1", lastUsedAtMillis = 0)

    @Test
    fun aSavedUserStartsTheirSessionAndGoesHome() = runTest {
        val store = FakeStore(last = SavedSession(den, rob), servers = 1)
        val signInManager = FakeSignInManager(store)
        val destination = SavedSessionCheck(store, signInManager).destination()

        assertEquals(StartDestination.Home, destination)
        assertEquals("token-1", signInManager.started.single().session.accessToken)
        assertEquals("Den", signInManager.started.single().serverName)
    }

    @Test
    fun savedServersWithoutAUserGoToTheServerList() = runTest {
        val store = FakeStore(last = null, servers = 1)
        val signInManager = FakeSignInManager(store)
        assertEquals(StartDestination.SelectServer, SavedSessionCheck(store, signInManager).destination())
        assertTrue(signInManager.started.isEmpty())
    }

    @Test
    fun nothingSavedGoesToAddServer() = runTest {
        assertEquals(StartDestination.AddServer, SavedSessionCheck(FakeStore(last = null, servers = 0), FakeSignInManager()).destination())
    }

    private class FakeStore(private val last: SavedSession?, private val servers: Int) : ServerStore {
        override suspend fun lastSession(): SavedSession? = last
        override suspend fun hasServers(): Boolean = servers > 0
        override fun observeServers(): Flow<List<SavedServer>> = emptyFlow()
        override suspend fun servers(): List<SavedServer> = emptyList()
        override suspend fun server(baseUrl: String): SavedServer? = null
        override suspend fun saveServer(baseUrl: String, kind: ServerKind, name: String) = Unit
        override suspend fun removeServer(baseUrl: String) = Unit
        override fun observeUsers(baseUrl: String): Flow<List<SavedUser>> = emptyFlow()
        override suspend fun users(baseUrl: String): List<SavedUser> = emptyList()
        override suspend fun saveUser(baseUrl: String, userId: String, userName: String, imageUrl: String?, accessToken: String) = Unit
        override suspend fun touchUser(baseUrl: String, userId: String) = Unit
        override suspend fun removeUser(baseUrl: String, userId: String) = Unit
    }

}
