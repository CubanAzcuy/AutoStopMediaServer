package gives.robert.lgtv.sdk.session

import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.storage.api.SavedServer
import gives.robert.lgtv.storage.api.SavedUser
import gives.robert.lgtv.storage.api.StoredPin
import gives.robert.lgtv.storage.api.StoredSubAccount
import gives.robert.lgtv.testing.FakeAccountLockStore
import gives.robert.lgtv.testing.FakeServerStore
import gives.robert.lgtv.testing.FakeSessionGraph
import kotlinx.coroutines.isActive
import kotlinx.coroutines.test.runTest
import gives.robert.lgtv.network.ServerAuth
import okhttp3.OkHttpClient
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class DefaultSignInManagerTest {
    private val den = SavedServer("http://den", ServerKind.JELLYFIN, "Den", addedAtMillis = 0, lastUsedAtMillis = 0)
    private val rob = SavedUser("http://den", "u1", "Rob", imageUrl = null, accessToken = "token-1", lastUsedAtMillis = 2)

    /** Used before Rob, no PIN: who a resume would find once Rob's gone. */
    private val ana = SavedUser("http://den", "u2", "Ana", imageUrl = null, accessToken = "token-2", lastUsedAtMillis = 1)

    private val store = FakeServerStore(listOf(den), listOf(rob, ana))
    private val locks = FakeAccountLockStore()

    private fun manager() = DefaultSignInManager({ active -> FakeSessionGraph(active) }, store, locks, OkHttpClient(), ServerAuth())

    @Test
    fun theLastUsedUserIsResumedAtStart() = runTest {
        val manager = manager()
        assertTrue(manager.resumeLastSession())
        assertEquals("u1", manager.signedIn.value?.active?.accountId)
    }

    @Test
    fun aUserWithAPinIsntResumed() = runTest {
        locks.savePin("http://den", "u1", StoredPin("aa", "bb"))
        val manager = manager()
        assertFalse(manager.resumeLastSession())
        assertNull(manager.signedIn.value)
    }

    @Test
    fun nobodyIsResumedOnceTheTvHasAChildProfile() = runTest {
        // Ana's child; Rob, used last, has no PIN.
        locks.insertSubAccount(StoredSubAccount("sub-1", "http://den", "u2", "Mia", maxAge = 6, pin = StoredPin("aa", "bb"), createdAtMillis = 0, lastUsedAtMillis = 0))
        val manager = manager()
        assertFalse(manager.resumeLastSession())
        assertNull(manager.signedIn.value)
    }

    @Test
    fun resumingWhileSignedInKeepsTheSession() = runTest {
        val manager = manager()
        manager.signIn(PrimaryAccountOwner(den, ana))
        val graph = manager.signedIn.value
        assertTrue(manager.resumeLastSession())
        assertTrue(manager.signedIn.value === graph)
    }

    @Test
    fun signingOutEndsTheSessionAndNothingIsResumed() = runTest {
        val manager = manager()
        manager.signIn(PrimaryAccountOwner(den, rob))
        val graph = checkNotNull(manager.signedIn.value)

        manager.signOut("Time's up")

        assertFalse(graph.sessionScope.isActive)
        assertEquals("Time's up", manager.signOutNotice.value)
        assertFalse(manager.resumeLastSession())
        assertNull(manager.signedIn.value)
    }

    @Test
    fun aRejectedTokenForgetsTheUserAndResumesNobody() = runTest {
        val manager = manager()
        val session = PrimaryAccountOwner(den, rob)
        manager.signIn(session)

        manager.rejected(session)

        assertEquals(listOf("u2"), store.users("http://den").map { user -> user.userId })
        assertFalse(manager.resumeLastSession())
        assertNull(manager.signedIn.value)
    }

    @Test
    fun aLateRejectionOfAnotherSessionIsIgnored() = runTest {
        val manager = manager()
        manager.signIn(PrimaryAccountOwner(den, ana))

        manager.rejected(PrimaryAccountOwner(den, rob))

        assertEquals("u2", manager.signedIn.value?.active?.accountId)
        assertEquals(2, store.users("http://den").size)
    }
}
