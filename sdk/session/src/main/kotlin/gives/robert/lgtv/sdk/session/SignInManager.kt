package gives.robert.lgtv.sdk.session

import android.util.Log
import dev.zacsweers.metro.AppScope
import dev.zacsweers.metro.ContributesBinding
import dev.zacsweers.metro.Inject
import dev.zacsweers.metro.SingleIn
import gives.robert.lgtv.storage.api.AccountLockStore
import gives.robert.lgtv.storage.api.ServerStore
import kotlinx.coroutines.cancel
import kotlinx.coroutines.channels.BufferOverflow
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.flow.asStateFlow
import okhttp3.OkHttpClient

/**
 * Who's signed in: holds the signed-in user's [SessionGraph] (their APIs, cache and screens), or
 * nothing. The only place a SessionGraph is made or dropped. App-wide: one for the whole app.
 *
 * - [signIn] after a sign-in, picking a saved user, or switching user. Always a new graph: the
 *   last user's caches and screens go with theirs.
 * - [signOut] to sign out.
 * - [rejected] when the server rejects the token (401): forgets the saved token, signs out, and
 *   sends the server's address on [kickedOut] so the app shows that server's users.
 */
interface SignInManager {
    /** The signed-in user's graph, or null when nobody is. AppNavigation shows Main from it. */
    val signedIn: StateFlow<SessionGraph?>

    /** Addresses of servers that rejected the session, in order. AppNavigation goes to their users. */
    val kickedOut: SharedFlow<String>

    /** Why the last session ended, when it says ("Time's up"); cleared by the next sign-in. Accounts shows it. */
    val signOutNotice: StateFlow<String?>

    fun signIn(active: AccountSession)

    /** Ends the session; [notice] says why (shown on Accounts). */
    fun signOut(notice: String? = null)

    suspend fun rejected(active: AccountSession)

    /**
     * Signs the last used saved user back in (their saved token; the server isn't asked, so it
     * works offline). False when nothing is saved, or when that user has a PIN (then it's asked
     * for: the app shows the accounts). For starting up, and for a screen restored after the app
     * was stopped in the background (it comes back without a session).
     */
    suspend fun resumeLastSession(): Boolean
}

@ContributesBinding(AppScope::class)
@SingleIn(AppScope::class)
@Inject
class DefaultSignInManager(
    /** Builds a new SessionGraph (Metro generates it). */
    private val graphFactory: SessionGraph.Factory,
    private val store: ServerStore,
    private val locks: AccountLockStore,
    /** The app's HTTP: its idle connections are closed when the user changes (see [forgetConnections]). */
    private val okHttp: OkHttpClient,
) : SignInManager {

    companion object {
        private const val TAG = "SignInManager"
    }

    private val _signedIn = MutableStateFlow<SessionGraph?>(null)
    override val signedIn: StateFlow<SessionGraph?> = _signedIn.asStateFlow()

    private val _kickedOut = MutableSharedFlow<String>(extraBufferCapacity = 1, onBufferOverflow = BufferOverflow.DROP_OLDEST)
    override val kickedOut: SharedFlow<String> = _kickedOut.asSharedFlow()

    private val _signOutNotice = MutableStateFlow<String?>(null)
    override val signOutNotice: StateFlow<String?> = _signOutNotice.asStateFlow()

    override fun signIn(active: AccountSession) {
        Log.i(TAG, "signing in to a ${active.kind} server")
        forgetConnections()
        _signOutNotice.value = null
        startOver(graphFactory.createSessionGraph(active))
    }

    override fun signOut(notice: String?) {
        Log.i(TAG, "signing out")
        forgetConnections()
        _signOutNotice.value = notice
        startOver(null)
    }

    /** [next] is the session now; what the last one had running (its clock, its watchers) stops. */
    private fun startOver(next: SessionGraph?) {
        val last = _signedIn.value
        _signedIn.value = next
        last?.sessionScope?.cancel()
    }

    override suspend fun resumeLastSession(): Boolean {
        val last = runCatching { store.lastSession() }.getOrNull() ?: return false
        if (runCatching { locks.pin(last.server.baseUrl, last.user.userId) != null }.getOrDefault(true)) return false
        signIn(PrimaryAccountOwner(last.server, last.user))
        return true
    }

    override suspend fun rejected(active: AccountSession) {
        // Only if it's still the signed-in session: a late 401 from a user we've switched away from is ignored.
        if (_signedIn.value?.active != active) return
        Log.w(TAG, "the ${active.kind} server turned the session down (401): signing out")
        active.user?.let { user -> store.removeUser(active.baseUrl, user.id) }
        signOut()
        _kickedOut.tryEmit(active.baseUrl)
    }

    /**
     * Closes the idle connections the last user's requests left open, so nothing of theirs (an
     * HTTP/2 connection to their server) is reused for the next. New ones open as needed.
     */
    private fun forgetConnections() {
        okHttp.connectionPool.evictAll()
    }
}
