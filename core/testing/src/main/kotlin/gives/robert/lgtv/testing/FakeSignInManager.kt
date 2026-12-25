package gives.robert.lgtv.testing

import gives.robert.lgtv.sdk.session.PrimaryAccountOwner
import gives.robert.lgtv.sdk.session.AccountSession
import gives.robert.lgtv.sdk.session.SessionGraph
import gives.robert.lgtv.sdk.session.SignInManager
import gives.robert.lgtv.storage.api.AccountLockStore
import gives.robert.lgtv.storage.api.ServerStore
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow

/**
 * The one [SignInManager] for tests: [signedIn] holds a [FakeSessionGraph] like the real one's,
 * starting as [signedInAs] (e.g. [TestSession]); sign-ins are recorded in [started].
 * [resumeLastSession] is the real one's rule: [store]'s last session, unless [locks] has a PIN for
 * it, and only before any session has started or ended; with no store, nothing.
 */
class FakeSignInManager(
    private val store: ServerStore? = null,
    private val locks: AccountLockStore? = null,
    signedInAs: AccountSession? = null,
) : SignInManager {
    val started = mutableListOf<AccountSession>()
    override val signedIn = MutableStateFlow<SessionGraph?>(signedInAs?.let(::FakeSessionGraph))
    override val kickedOut = MutableSharedFlow<String>()
    override val signOutNotice = MutableStateFlow<String?>(null)

    /** Each signOut's notice, in order. */
    val signedOut = mutableListOf<String?>()

    private var hadSession = signedInAs != null

    override fun signIn(active: AccountSession) {
        started += active
        signOutNotice.value = null
        startOver(FakeSessionGraph(active))
    }

    override fun signOut(notice: String?) {
        signedOut += notice
        signOutNotice.value = notice
        startOver(null)
    }

    override suspend fun rejected(active: AccountSession) = Unit

    override suspend fun resumeLastSession(): Boolean {
        if (hadSession) return signedIn.value != null
        val last = store?.lastSession() ?: return false
        if (locks?.pin(last.server.baseUrl, last.user.userId) != null) return false
        signIn(PrimaryAccountOwner(last.server, last.user))
        return true
    }

    private fun startOver(next: SessionGraph?) {
        // A graph a test put in signedIn itself may have no scope to stop.
        val last = signedIn.value as? FakeSessionGraph
        hadSession = true
        signedIn.value = next
        last?.sessionScope?.cancel()
    }
}
