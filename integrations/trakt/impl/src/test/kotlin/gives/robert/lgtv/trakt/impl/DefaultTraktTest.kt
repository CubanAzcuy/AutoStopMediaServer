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
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.awaitCancellation
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.time.Duration
import kotlin.time.Duration.Companion.days
import kotlin.time.Duration.Companion.hours
import kotlin.time.Duration.Companion.minutes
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
            links.value = mapOf(rob to StoredTraktLink("rob", "old-access", "old-refresh", expiresAtMillis = 30.minutes.inWholeMilliseconds))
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

    /** Trakt's tokens last a day: refreshing one that has hours left would do it on every call. */
    @Test
    fun aTokenWithHoursLeftIsUsedAsItIs() = runTest {
        val api = ScriptedTrakt()
        trakt(api, linked(expiresIn = 23.hours)).scrobble(rob, ScrobbleAction.START, matrix, 0.0)
        assertEquals(emptyList<String>(), api.refreshed)
        assertEquals(listOf("access"), api.tokensUsed)
    }

    @Test
    fun aTraktThatDoesNotAnswerHoldsNothingUp() = runTest {
        val slow = object : TraktApi by ScriptedTrakt() {
            var asked = 0
            override suspend fun watched(accessToken: String): TraktWatched {
                asked++
                awaitCancellation()
            }
        }
        val trakt = trakt(slow, linked())
        val started = testScheduler.currentTime
        List(4) { async { trakt.watched(rob) } }.awaitAll().forEach { watched -> assertTrue(watched.isEmpty) }
        // All at once, not one after the other, and the four asked once.
        assertEquals(1_000L, testScheduler.currentTime - started)
        assertEquals(1, slow.asked)
    }

    @Test
    fun aSlowAnswerIsThereTheNextTime() = runTest {
        val slow = object : TraktApi by ScriptedTrakt() {
            override suspend fun watched(accessToken: String): TraktWatched {
                delay(5.seconds)
                return TraktWatched(movies = listOf(TraktIds(tmdb = 603)), episodes = emptyList())
            }
        }
        val trakt = trakt(slow, linked())
        assertTrue(trakt.watched(rob).isEmpty)
        advanceTimeBy(5.seconds)
        assertTrue(trakt.watched(rob).has(matrix))
        // Old by now: still given at once, while it's asked again.
        advanceTimeBy(6.minutes)
        val before = testScheduler.currentTime
        assertTrue(trakt.watched(rob).has(matrix))
        assertEquals(before, testScheduler.currentTime)
    }

    @Test
    fun aTraktThatFailsIsLeftAloneForAWhile() = runTest {
        val failing = object : TraktApi by ScriptedTrakt() {
            var asked = 0
            override suspend fun watched(accessToken: String): TraktWatched {
                asked++
                throw TraktException("Trakt returned 503")
            }
        }
        val trakt = trakt(failing, linked())
        repeat(3) { assertTrue(trakt.watched(rob).isEmpty) }
        assertEquals(1, failing.asked)
        advanceTimeBy(61.seconds)
        trakt.watched(rob)
        runCurrent()
        assertEquals(2, failing.asked)
    }

    @Test
    fun aRevokedSignInIsForgotten() = runTest {
        val revoked = object : TraktApi by ScriptedTrakt() {
            override suspend fun refresh(refreshToken: String): TraktTokens = throw TraktRevokedException()
        }
        val store = linked(expiresIn = 30.minutes)
        val trakt = trakt(revoked, store)
        trakt.scrobble(rob, ScrobbleAction.START, matrix, 0.0)
        assertEquals(TraktLink.NotLinked, trakt.link(rob).first())
        assertTrue(store.links.value.isEmpty())
    }

    @Test
    fun aRefreshThatOnlyFailsKeepsTheSignIn() = runTest {
        val offline = object : TraktApi by ScriptedTrakt() {
            override suspend fun refresh(refreshToken: String): TraktTokens = throw TraktException("Trakt request failed")
        }
        val store = linked(expiresIn = 30.minutes)
        trakt(offline, store).scrobble(rob, ScrobbleAction.START, matrix, 0.0)
        assertTrue(rob in store.links.value)
    }

    @Test
    fun beingToldToSlowDownPollsLessOften() = runTest {
        val times = mutableListOf<Long>()
        val hasty = object : TraktApi by ScriptedTrakt() {
            override suspend fun pollDeviceAuth(code: TraktDeviceCode): TraktTokens? {
                times += testScheduler.currentTime
                if (times.size == 1) throw TraktSlowDownException()
                return null
            }
        }
        trakt(hasty).startLinking(rob)
        advanceTimeBy(26.seconds)
        assertEquals(listOf(5_000L, 15_000L, 25_000L), times)
    }

    @Test
    fun pollAnswersMeanWhatTraktSays() {
        assertEquals(DevicePoll.Approved, devicePollOf(200))
        assertEquals(DevicePoll.Pending, devicePollOf(400))
        assertEquals(DevicePoll.SlowDown, devicePollOf(429))
        assertEquals(DevicePoll.Failed("Access denied by user"), devicePollOf(418))
        assertEquals(DevicePoll.Failed("Code already used"), devicePollOf(409))
        assertEquals(DevicePoll.Failed("Code expired, start sign-in again"), devicePollOf(410))
        assertEquals(DevicePoll.Failed("Invalid device code"), devicePollOf(404))
    }

    @Test
    fun pagesAndRevokedGrantsAreRecognised() {
        assertEquals(1, pageCountOf(null))
        assertEquals(1, pageCountOf("odd"))
        assertEquals(3, pageCountOf("3"))
        assertTrue(isRevokedGrant(401, """{"error":"invalid_grant"}"""))
        assertTrue(isRevokedGrant(400, """{"error":"invalid_grant"}"""))
        assertTrue(!isRevokedGrant(401, """{"error":"invalid_client"}"""))
        assertTrue(!isRevokedGrant(500, "invalid_grant"))
    }

    private fun linked(expiresIn: Duration = 90.days) = FakeTraktLinkStore().apply {
        links.value = mapOf(rob to StoredTraktLink("rob", "access", "refresh", expiresAtMillis = expiresIn.inWholeMilliseconds))
    }
}
