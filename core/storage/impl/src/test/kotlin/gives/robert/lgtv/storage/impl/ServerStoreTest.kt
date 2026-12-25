package gives.robert.lgtv.storage.impl

import app.cash.sqldelight.driver.jdbc.sqlite.JdbcSqliteDriver
import app.cash.turbine.test
import gives.robert.lgtv.commonsense.api.CommonSenseReview
import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.storage.api.AccountKey
import gives.robert.lgtv.storage.api.CatalogItem
import gives.robert.lgtv.storage.api.CatalogKind
import gives.robert.lgtv.storage.api.LibraryOwner
import gives.robert.lgtv.storage.api.StoredEndingReport
import gives.robert.lgtv.storage.api.StoredTraktLink
import gives.robert.lgtv.storage.api.SavedServer
import gives.robert.lgtv.storage.api.SavedUser
import gives.robert.lgtv.storage.api.ServerStore
import gives.robert.lgtv.storage.db.LookingGlassDatabase
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.flow.first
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

    private val film = CatalogItem(
        itemId = "m1", kind = CatalogKind.MOVIE, title = "Film", sortName = "film", year = 2000,
        overview = null, genres = emptyList(), officialRating = "PG", posterUrl = null,
    )

    private val review = CommonSenseReview(
        url = "https://example.org/film", title = "Film", year = 2000, mediaType = "movie", ageRecommendation = 8,
        officialRating = "PG", overallRating = 4, parentsSay = null, kidsSay = null, verdict = null, contentAreas = emptyMap(),
    )

    private fun database(): LookingGlassDatabase {
        val driver = JdbcSqliteDriver(JdbcSqliteDriver.IN_MEMORY, Properties().apply { put("foreign_keys", "true") })
        LookingGlassDatabase.Schema.create(driver)
        return createDatabase(driver)
    }

    private fun TestScope.store(io: CoroutineDispatcher = StandardTestDispatcher(testScheduler)): ServerStore =
        SqlServerStore(database(), io = io, clock = clock)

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
    fun signingInAgainKeepsTheSavedLibrary() = runTest {
        val database = database()
        val io = StandardTestDispatcher(testScheduler)
        val store = SqlServerStore(database, io = io, clock = clock)
        val catalog = SqlCatalogStore(database, io = io, clock = clock)
        val owner = LibraryOwner("http://a:8096", "1")
        store.saveServer("http://a:8096", ServerKind.JELLYFIN, "Den")
        store.saveUser("http://a:8096", "1", "Rob", null, "token")
        catalog.saveLibrary(owner, CatalogKind.MOVIE, listOf(film))

        clock.nowMillis = 2_000
        store.saveUser("http://a:8096", "1", "Robert", "http://a:8096/rob.png", "token-2")

        assertEquals(listOf(film), catalog.items(owner, listOf("m1")))
        val user = store.users("http://a:8096").single()
        assertEquals(SavedUser("http://a:8096", "1", "Robert", "http://a:8096/rob.png", "token-2", 2_000), user)
    }

    @Test
    fun savingAReviewAgainKeepsTheOtherTitlesLinkedToIt() = runTest {
        val catalog = SqlCatalogStore(database(), io = StandardTestDispatcher(testScheduler), clock = clock)
        catalog.saveCommonSense("http://a:8096", mapOf("m1" to review), notFound = emptyList())
        catalog.saveCommonSense("http://b:32400", mapOf("9" to review.copy(ageRecommendation = 9)), notFound = emptyList())

        assertEquals(9, catalog.observeCommonSense("http://a:8096", "m1").first()?.ageRecommendation)
    }

    @Test
    fun removingAServerLeavesNothingSavedForIt() = runTest {
        val database = database()
        val io = StandardTestDispatcher(testScheduler)
        val store = SqlServerStore(database, io = io, clock = clock)
        val catalog = SqlCatalogStore(database, io = io, clock = clock)
        val traktLinks = SqlTraktLinkStore(database)
        val reports = SqlEndingReportStore(database, io = io)
        val account = AccountKey("http://a:8096", "1")
        store.saveServer("http://a:8096", ServerKind.JELLYFIN, "Den")
        store.saveUser("http://a:8096", "1", "Rob", null, "token")
        traktLinks.save(account, StoredTraktLink("rob", "access", "refresh", 5_000))
        catalog.setOwnAge("http://a:8096", "m1", 12)
        catalog.saveCommonSense("http://a:8096", mapOf("m1" to review), notFound = emptyList())
        catalog.saveCandidates("http://a:8096", mapOf("m2" to listOf("https://example.org/review")))
        reports.save(
            StoredEndingReport(
                baseUrl = "http://a:8096", accountId = "1", accountName = "Rob", itemId = "m1", title = "Film",
                filePath = null, positionMs = 1, runtimeMs = null, reportedAtMillis = 1,
            ),
        )

        store.removeServer("http://a:8096")

        assertNull(traktLinks.link(account).first())
        assertNull(catalog.observeOwnAge("http://a:8096", "m1").first())
        assertNull(catalog.observeCommonSense("http://a:8096", "m1").first())
        assertTrue(catalog.candidates("http://a:8096").isEmpty())
        assertTrue(reports.unsent().isEmpty())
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
