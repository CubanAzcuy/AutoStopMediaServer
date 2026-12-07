package gives.robert.lgtv.testing

import gives.robert.lgtv.sdk.session.PrimaryAccountOwner
import gives.robert.lgtv.sdk.session.AccountSession
import gives.robert.lgtv.sdk.session.SessionGraph
import gives.robert.lgtv.sdk.session.SignInManager
import gives.robert.lgtv.storage.api.AccountLockStore
import gives.robert.lgtv.storage.api.ServerStore
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow

/**
 * The one [SignInManager] for tests: records sign-ins in [started] (no session graph is made).
 * [resumeLastSession] resumes [store]'s last session unless [locks] has a PIN for it, like the real
 * one; with no store, nothing.
 */
class FakeSignInManager(private val store: ServerStore? = null, private val locks: AccountLockStore? = null) : SignInManager {
    val started = mutableListOf<AccountSession>()
    override val signedIn = MutableStateFlow<SessionGraph?>(null)
    override val kickedOut = MutableSharedFlow<String>()

    override fun signIn(active: AccountSession) {
        started += active
    }

    override val signOutNotice = MutableStateFlow<String?>(null)

    /** Each signOut's notice, in order. */
    val signedOut = mutableListOf<String?>()

    override fun signOut(notice: String?) {
        signedOut += notice
        signOutNotice.value = notice
    }

    override suspend fun rejected(active: AccountSession) = Unit

    override suspend fun resumeLastSession(): Boolean {
        val last = store?.lastSession() ?: return false
        if (locks?.pin(last.server.baseUrl, last.user.userId) != null) return false
        signIn(PrimaryAccountOwner(last.server, last.user))
        return true
    }
}
