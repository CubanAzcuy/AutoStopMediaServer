package gives.robert.lgtv.storage.impl

import app.cash.sqldelight.driver.jdbc.sqlite.JdbcSqliteDriver
import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.storage.api.AccountKey
import gives.robert.lgtv.storage.api.StoredChoice
import gives.robert.lgtv.storage.api.StoredPin
import gives.robert.lgtv.storage.api.StoredSubAccount
import gives.robert.lgtv.storage.api.StoredTraktLink
import gives.robert.lgtv.storage.db.LookingGlassDatabase
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Properties

/** The real SQL on an in-memory SQLite database: rows in, rows out. */
class AccountLockStoreTest {
    private class Stores(
        val servers: SqlServerStore,
        val locks: SqlAccountLockStore,
        val items: SqlAccountItemStore,
        val traktLinks: SqlTraktLinkStore,
    )

    private fun TestScope.stores(): Stores {
        val driver = JdbcSqliteDriver(JdbcSqliteDriver.IN_MEMORY, Properties().apply { put("foreign_keys", "true") })
        LookingGlassDatabase.Schema.create(driver)
        val database = createDatabase(driver)
        val io = StandardTestDispatcher(testScheduler)
        return Stores(
            SqlServerStore(database, io = io),
            SqlAccountLockStore(database, io = io),
            SqlAccountItemStore(database, io = io),
            SqlTraktLinkStore(database),
        )
    }

    private val mia = StoredSubAccount("sub-1", "http://den", "u1", "Mia", maxAge = null, StoredPin("aa", "bb"), 1, 1)

    @Test
    fun pinsAndSubAccountsRoundTrip() = runTest {
        val locks = stores().locks
        locks.savePin("http://den", "u1", StoredPin("hash", "salt"))
        assertEquals(StoredPin("hash", "salt"), locks.pin("http://den", "u1"))

        locks.insertSubAccount(mia)
        assertEquals(mia, locks.subAccount("sub-1"))
        locks.setMaxAge("sub-1", 8)
        assertEquals(8, locks.subAccounts("http://den", "u1").single().maxAge)
        locks.setMaxAge("sub-1", null)
        assertNull("all ages", locks.subAccount("sub-1")?.maxAge)
    }

    @Test
    fun signingInAgainKeepsThemAndRemovingTheServerDropsThem() = runTest {
        val stores = stores()
        val (servers, locks, items) = Triple(stores.servers, stores.locks, stores.items)
        servers.saveServer("http://den", ServerKind.JELLYFIN, "Den")
        servers.saveUser("http://den", "u1", "Rob", null, "token-1")
        locks.savePin("http://den", "u1", StoredPin("hash", "salt"))
        locks.insertSubAccount(mia)
        val miasKey = AccountKey("http://den", "sub:sub-1")
        items.setFavorite(miasKey, "m1", favorite = true)
        items.saveChoice(miasKey, "m1", StoredChoice("v1", "2", "jpn", null, null))

        servers.saveUser("http://den", "u1", "Rob", null, "token-2")
        servers.removeUser("http://den", "u1")
        assertEquals(StoredPin("hash", "salt"), locks.pin("http://den", "u1"))
        assertEquals(1, locks.subAccounts("http://den", "u1").size)

        servers.removeServer("http://den")
        assertNull(locks.pin("http://den", "u1"))
        assertTrue(locks.subAccounts("http://den", "u1").isEmpty())
        assertTrue(items.favorites(miasKey).isEmpty())
        assertNull(items.choice(miasKey, "m1"))
    }

    @Test
    fun removingASubAccountRemovesItsOwnRowsOnly() = runTest {
        val stores = stores()
        val (locks, items) = stores.locks to stores.items
        val owner = AccountKey("http://den", "u1")
        val miasKey = AccountKey("http://den", "sub:sub-1")
        locks.insertSubAccount(mia)
        for (account in listOf(owner, miasKey)) {
            items.setFavorite(account, "m1", favorite = true)
            items.saveChoice(account, "m1", StoredChoice("v1", "2", "jpn", null, null))
            items.saveProgress(account, "m1", positionMs = 1_000, played = false)
            stores.traktLinks.save(account, StoredTraktLink("name", "access", "refresh", 5_000))
        }

        locks.deleteSubAccount("sub-1")

        assertNull(locks.subAccount("sub-1"))
        assertTrue(items.favorites(miasKey).isEmpty())
        assertNull(items.choice(miasKey, "m1"))
        assertTrue(items.progress(miasKey).isEmpty())
        assertNull(stores.traktLinks.link(miasKey).first())
        assertEquals(listOf("m1"), items.favorites(owner))
        assertNotNull(items.choice(owner, "m1"))
        assertEquals(1, items.progress(owner).size)
        assertNotNull(stores.traktLinks.link(owner).first())
    }

    @Test
    fun favoritesAndPicksArePerAccount() = runTest {
        val items = stores().items
        val rob = AccountKey("http://den", "u1")
        val mia = AccountKey("http://den", "sub:sub-1")
        items.setFavorite(rob, "m1", favorite = true)
        items.setFavorite(mia, "m2", favorite = true)
        assertEquals(listOf("m1"), items.favorites(rob))
        assertEquals(listOf("m2"), items.favorites(mia))
        items.setFavorite(rob, "m1", favorite = false)
        assertTrue(items.favorites(rob).isEmpty())

        items.saveChoice(mia, "m2", StoredChoice("v1", "2", "jpn", "5", "eng"))
        assertEquals(StoredChoice("v1", "2", "jpn", "5", "eng"), items.choice(mia, "m2"))
        assertNull(items.choice(rob, "m2"))
    }
}
