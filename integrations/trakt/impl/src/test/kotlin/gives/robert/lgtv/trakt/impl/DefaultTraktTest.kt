package gives.robert.lgtv.trakt.impl

import gives.robert.lgtv.trakt.api.TraktLink
import gives.robert.lgtv.storage.api.AccountKey
import gives.robert.lgtv.storage.api.StoredTraktLink
import gives.robert.lgtv.testing.FakeTraktLinkStore
import gives.robert.lgtv.testing.TestClock
import gives.robert.lgtv.trakt.api.ScrobbleAction
import gives.robert.lgtv.trakt.api.TraktIds
import gives.robert.lgtv.trakt.api.TraktMedia
import gives.robert.lgtv.trakt.api.TraktWatched
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.time.Duration.Companion.days
import kotlin.time.Duration.Companion.seconds

class DefaultTraktTest {
    private val rob = AccountKey("http://den", "u1")
    private val mia = AccountKey("http://den", "sub:mia")
    private val matrix = TraktMedia.Movie(TraktIds(tmdb = 603))

    /** Trakt as a script: approved after [pollsBeforeApproval] polls. */
    private class ScriptedTrakt(private val pollsBeforeApproval: Int = 1) : TraktApi {
        var polls = 0
        val refreshed = mutableListOf<String>()
        val tokensUsed = mutableListOf<String>()
        override val configured = true
        override suspend fun startDeviceAuth() = TraktDeviceCode("device", "ABCD1234", "https://trakt.tv/activate", intervalSeconds = 5, expiresInSeconds = 600)
        override suspend fun pollDeviceAuth(code: TraktDeviceCode): TraktTokens? =
            if (++polls > pollsBeforeApproval) TraktTokens("access", "refresh", expiresInSeconds = 90.days.inWholeSeconds) else null
        override suspend fun refresh(refreshToken: String): TraktTokens {
            refreshed += refreshToken
            return TraktTokens("new-access", "new-refresh", expiresInSeconds = 90.days.inWholeSeconds)
        }
        override suspend fun username(accessToken: String) = "rob"
        override suspend fun scrobble(accessToken: String, action: ScrobbleAction, media: TraktMedia, progressPercent: Double) {
            tokensUsed += accessToken
        }
        override suspend fun addToHistory(accessToken: String, media: List<TraktMedia>) = Unit
        override suspend fun removeFromHistory(accessToken: String, media: List<TraktMedia>) = Unit
        override suspend fun watched(accessToken: String) = TraktWatched(movies = listOf(TraktIds(tmdb = 603)), episodes = emptyList())
    }

    private fun TestScope.trakt(api: TraktApi, store: FakeTraktLinkStore = FakeTraktLinkStore(), clock: TestClock = TestClock()) =
        DefaultTrakt(api, store, clock, timeSource = testScheduler.timeSource, scope = backgroundScope)

    @Test
    fun linkingShowsTheCodeThenTheAccount() = runTest {
        val store = FakeTraktLinkStore()
        val trakt = trakt(ScriptedTrakt(pollsBeforeApproval = 1), store)
        assertEquals(TraktLink.NotLinked, trakt.link(rob).first())

        trakt.startLinking(rob)
        runCurrent()
        assertEquals(TraktLink.Waiting("ABCD1234", "https://trakt.tv/activate"), trakt.link(rob).first())

        advanceTimeBy(11.seconds)
        assertEquals(TraktLink.Linked("rob"), trakt.link(rob).first())
        // Only the account that linked.
        assertEquals(TraktLink.NotLinked, trakt.link(mia).first())
        assertEquals("access", store.links.value.getValue(rob).accessToken)
    }

    @Test
    fun cancellingGoesBackToNotLinked() = runTest {
        val trakt = trakt(ScriptedTrakt(pollsBeforeApproval = 100))
        trakt.startLinking(rob)
        runCurrent()
        trakt.cancelLinking(rob)
        advanceTimeBy(60.seconds)
        assertEquals(TraktLink.NotLinked, trakt.link(rob).first())
    }

    @Test
    fun aTokenAboutToRunOutIsRefreshedFirst() = runTest {
        val api = ScriptedTrakt()
        val clock = TestClock(nowMillis = 0)
        val store = FakeTraktLinkStore().apply {
            links.value = mapOf(rob to StoredTraktLink("rob", "old-access", "old-refresh", expiresAtMillis = 12 * 60 * 60 * 1000L))
        }
        trakt(api, store, clock).scrobble(rob, ScrobbleAction.START, matrix, 0.0)
        assertEquals(listOf("old-refresh"), api.refreshed)
        assertEquals(listOf("new-access"), api.tokensUsed)
        assertEquals("new-access", store.links.value.getValue(rob).accessToken)
    }

    @Test
    fun watchedIsReadBackAndNotLinkedHasNothing() = runTest {
        val store = FakeTraktLinkStore().apply {
            links.value = mapOf(rob to StoredTraktLink("rob", "access", "refresh", expiresAtMillis = 90.days.inWholeMilliseconds))
        }
        val trakt = trakt(ScriptedTrakt(), store)
        assertTrue(trakt.watched(rob).has(matrix))
        assertTrue(trakt.watched(mia).isEmpty)
    }
}
