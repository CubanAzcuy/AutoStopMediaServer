package gives.robert.lgtv.storage.impl

import app.cash.sqldelight.driver.jdbc.sqlite.JdbcSqliteDriver
import app.cash.turbine.test
import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.storage.api.SavedServer
import gives.robert.lgtv.storage.api.SavedUser
import gives.robert.lgtv.storage.api.ServerStore
import gives.robert.lgtv.storage.db.LookingGlassDatabase
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import gives.robert.lgtv.testing.TestClock
import java.util.Properties

/** Runs the real SQL against an in-memory SQLite database on the JVM, with foreign keys on like the app. */
class ServerStoreTest {

    /** Moved by hand: what "now" is when a row is saved. */
    private val clock = TestClock(1_000L)

    private fun TestScope.store(io: CoroutineDispatcher = StandardTestDispatcher(testScheduler)): ServerStore {
        val driver = JdbcSqliteDriver(JdbcSqliteDriver.IN_MEMORY, Properties().apply { put("foreign_keys", "true") })
        LookingGlassDatabase.Schema.create(driver)
        return SqlServerStore(createDatabase(driver), io = io, clock = clock)
    }

    @Test
    fun serversSaveRenameAndOrderByLastUsed() = runTest {
        val store = store()
        assertFalse(store.hasServers())

        store.saveServer("http://a:8096", ServerKind.JELLYFIN, "Den")
        clock.nowMillis = 2_000
        store.saveServer("http://b:32400", ServerKind.PLEX, "Office")
        assertTrue(store.hasServers())
        assertEquals(listOf("http://b:32400", "http://a:8096"), store.servers().map { it.baseUrl })
        assertEquals(ServerKind.PLEX, store.server("http://b:32400")!!.kind)

        clock.nowMillis = 3_000
        store.saveServer("http://a:8096", ServerKind.JELLYFIN, "Living room")
        val serverA = store.server("http://a:8096")!!
        assertEquals("Living room", serverA.name)
        assertEquals(1_000, serverA.addedAtMillis) // kept on update
        assertEquals("http://a:8096", store.servers().first().baseUrl)
    }

    @Test
    fun usersBelongToTheirServerAndResumeTheLastSession() = runTest {
        val store = store()
        store.saveServer("http://a:8096", ServerKind.JELLYFIN, "Den")
        store.saveServer("http://b:32400", ServerKind.PLEX, "Office")

        clock.nowMillis = 2_000
        store.saveUser("http://a:8096", "1", "Rob", null, "token-a")
        clock.nowMillis = 3_000
        // Same id on another server is a different user.
        store.saveUser("http://b:32400", "1", "Kid", null, "token-b")
        assertEquals(listOf("Rob"), store.users("http://a:8096").map { it.userName })

        val last = store.lastSession()!!
        assertEquals("http://b:32400", last.server.baseUrl)
        assertEquals(ServerKind.PLEX, last.server.kind)
        assertEquals("token-b", last.user.accessToken)

        // A new token for the same user replaces the old one.
        clock.nowMillis = 4_000
        store.saveUser("http://a:8096", "1", "Rob", null, "token-a2")
        assertEquals("token-a2", store.lastSession()!!.user.accessToken)
        assertEquals("http://a:8096", store.servers().first().baseUrl) // signing in marks the server used

        store.removeUser("http://a:8096", "1")
        assertEquals(emptyList<SavedUser>(), store.users("http://a:8096"))
    }

    @Test
    fun removingAServerRemovesItsUsers() = runTest {
        val store = store()
        store.saveServer("http://a:8096", ServerKind.JELLYFIN, "Den")
        store.saveUser("http://a:8096", "1", "Rob", null, "token")

        store.removeServer("http://a:8096")

        assertNull(store.server("http://a:8096"))
        assertEquals(emptyList<SavedUser>(), store.users("http://a:8096"))
        assertNull(store.lastSession())
    }

    @Test(expected = Exception::class)
    fun aUserNeedsASavedServer() = runTest {
        store().saveUser("http://nowhere", "1", "Rob", null, "token")
    }

    @Test
    fun observeServersEmitsOnChange() = runTest {
        val store = store()
        store.observeServers().test {
            assertEquals(emptyList<SavedServer>(), awaitItem())
            store.saveServer("http://a:8096", ServerKind.JELLYFIN, "Den")
            assertEquals(listOf("Den"), awaitItem().map { it.name })
            cancelAndIgnoreRemainingEvents()
        }
    }
}
